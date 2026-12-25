import
  std/[atomics, json, locks, nativesockets, net, strutils, unittest],
  knobby/[after_dark, controls_state, ipc]

type
  MockHealthState = object
    statusCode: int
    body: string

var
  mockLock: Lock
  mockHealth {.guard: mockLock.}: MockHealthState
  mockStop: Atomic[bool]
  sshCalls {.threadvar.}: seq[tuple[cmd: string, args: seq[string]]]

initLock(mockLock)

proc recordTrigger(command: string, args: seq[string]) {.gcsafe.} =
  ## Capture SSH start/stop dispatches without touching Azem.
  {.cast(gcsafe).}:
    sshCalls.add((cmd: command, args: args))

proc handleMockHealthClient(client: Socket) =
  ## Serve one local /health response with configurable HTTP status and JSON body.
  defer: client.close()
  var line = ""
  try:
    client.readLine(line, timeout = 1000)
    while true:
      var header = ""
      client.readLine(header, timeout = 1000)
      if header.len == 0 or header == "\r\L": break
  except TimeoutError, OSError:
    return
  var
    code = 200
    body = ""
  {.cast(gcsafe).}:
    withLock mockLock:
      code = mockHealth.statusCode
      body = mockHealth.body
  let
    statusText = case code
      of 200: "200 OK"
      of 503: "503 Service Unavailable"
      else: "500 Internal Server Error"
    reply = "HTTP/1.1 " & statusText & "\r\n" &
      "Content-Type: application/json\r\n" &
      "Content-Length: " & $body.len & "\r\n" &
      "Connection: close\r\n\r\n" & body
  client.send(reply)

proc runMockHealthServer(server: Socket) {.thread.} =
  ## Accept local /health test probes until mockStop is asserted.
  while not mockStop.load():
    var readable = @[server.getFd()]
    if selectRead(readable, 50) <= 0: continue
    var client: Socket
    try:
      server.accept(client)
      handleMockHealthClient(client)
    except OSError:
      if not mockStop.load(): continue

suite "Azem After Dark control":
  setup:
    sshCalls = @[]

  test "parses HTTP 200 ready, 503 loading, exit 7 off, and errors":
    check parseAfterDarkHealth("""{"status":"ok","state":"ready"}""" & "\n200", "", 0).state == ready
    check parseAfterDarkHealth("\n200", "", 0).state == ready
    check parseAfterDarkHealth("""{"status":"loading","state":"loading"}""" & "\n200", "", 0).state == loading
    check parseAfterDarkHealth("""{"status":"loading"}""" & "\n503", "", 0).state == loading
    check parseAfterDarkHealth("\n000", "Failed to connect", 7).state == off
    let errTimeout = parseAfterDarkHealth("", "Operation timed out", 28)
    check errTimeout.state == unknown and "timed out" in errTimeout.error
    let err500 = parseAfterDarkHealth("boom\n500", "", 0)
    check err500.state == unknown and err500.error == "HTTP 500"

  test "state machine toggles OFF/ON with immediate pending feedback and debounces transient blips":
    var ctrl: AfterDarkControl
    check ctrl.face(100) == "unavailable"
    ctrl.press(100)
    check not ctrl.queued

    ctrl.observe(AfterDarkSnapshot(state: off), 100)
    check ctrl.face(100) == "off"
    ctrl.press(101)
    check ctrl.queued and ctrl.target == ready
    check ctrl.face(101) == "running"
    ctrl.queued = false
    ctrl.observe(AfterDarkSnapshot(state: loading), 2000)
    check ctrl.face(2000) == "running"
    ctrl.observe(AfterDarkSnapshot(state: ready), 12_000)
    check ctrl.face(12_000) == "ready"
    check ctrl.deadline == 0

    # Transient single and double HTTP failures hold ON without flickering to ERR.
    let errSnap = AfterDarkSnapshot(state: unknown, error: "curl exit 28")
    ctrl.observe(errSnap, 17_000)
    check ctrl.consecutiveFailures == 1
    check ctrl.face(17_000) == "ready"
    ctrl.observe(errSnap, 19_000)
    check ctrl.consecutiveFailures == 2
    check ctrl.face(19_000) == "ready"

    # Recovery resets consecutive failures.
    ctrl.observe(AfterDarkSnapshot(state: ready), 21_000)
    check ctrl.consecutiveFailures == 0
    check ctrl.face(21_000) == "ready"

    # Three consecutive failures transition cleanly to ERR; recovery returns immediately to ON.
    ctrl.observe(errSnap, 26_000)
    ctrl.observe(errSnap, 28_000)
    check ctrl.face(28_000) == "ready"
    ctrl.observe(errSnap, 30_000)
    check ctrl.consecutiveFailures == 3
    check ctrl.face(30_000) == "unavailable"
    ctrl.press(30_001)
    check not ctrl.queued

    ctrl.observe(AfterDarkSnapshot(state: ready), 32_000)
    check ctrl.consecutiveFailures == 0
    check ctrl.face(32_000) == "ready"

    # Pressing ON queues stop and enters amber pending until off is observed.
    ctrl.press(33_000)
    check ctrl.queued and ctrl.target == off
    check ctrl.face(33_000) == "running"
    ctrl.queued = false
    ctrl.observe(AfterDarkSnapshot(state: off), 35_000)
    check ctrl.face(35_000) == "off"

    # Stale observations become unavailable.
    check ctrl.face(35_000 + FreshMs + 1) == "unavailable"

  test "real curl polls local /health (200, 503, refused) and SSH triggers start/stop scripts":
    let server = newSocket()
    server.setSockOpt(OptReuseAddr, true)
    server.bindAddr(Port(0), "127.0.0.1")
    server.listen()
    let
      (_, port) = server.getLocalAddr()
      url = "http://127.0.0.1:" & $uint16(port) & "/health"
    withLock mockLock:
      mockHealth = MockHealthState(statusCode: 200, body: """{"status":"ok","state":"ready"}""")
    mockStop.store(false)
    var serverThread: Thread[Socket]
    createThread(serverThread, runMockHealthServer, server)
    var serverRunning = true
    defer:
      if serverRunning:
        mockStop.store(true)
        joinThread(serverThread)
        server.close()

    # HTTP 200 -> ready.
    let baseNow = monotonicMs() + 20_000
    pollAfterDark(true, trigger = recordTrigger, url = url, now = baseNow)
    check afterDarkStatus()["state"].getStr() == "ready"
    check controlVisualState("afterDark", readControlStatus()) == "ready"
    check "ON" in controlStatusDescription("afterDark", readControlStatus())

    # Pressing ON triggers ~/bin/after-dark-stop on monofuel@10.11.2.22.
    requestAfterDark()
    check afterDarkStatus()["state"].getStr() == "running"
    pollAfterDark(false, trigger = recordTrigger, url = url)
    check sshCalls.len == 1
    check sshCalls[0].cmd == "ssh"
    check AfterDarkSshTarget in sshCalls[0].args
    check sshCalls[0].args[^1] == AfterDarkStopScript

    # HTTP 503 -> loading ("running").
    withLock mockLock:
      mockHealth = MockHealthState(statusCode: 503, body: """{"status":"loading"}""")
    pollAfterDark(true, trigger = recordTrigger, url = url, now = baseNow + 10_000)
    check afterDarkStatus()["state"].getStr() == "running"
    check afterDarkStatus()["observation"].getStr() == "loading"

    # Closing the server causes connection refused (curl exit 7) -> off.
    mockStop.store(true)
    joinThread(serverThread)
    server.close()
    serverRunning = false
    pollAfterDark(true, trigger = recordTrigger, url = url, now = baseNow + 20_000)
    check afterDarkStatus()["state"].getStr() == "off"
    check afterDarkStatus()["observation"].getStr() == "off"
    check controlVisualState("afterDark", readControlStatus()) == ""

    # Pressing OFF triggers ~/bin/after-dark-start on monofuel@10.11.2.22.
    requestAfterDark()
    check afterDarkStatus()["state"].getStr() == "running"
    pollAfterDark(false, trigger = recordTrigger, url = url)
    check sshCalls.len == 2
    check sshCalls[1].cmd == "ssh"
    check AfterDarkSshTarget in sshCalls[1].args
    check sshCalls[1].args[^1] == AfterDarkStartScript
