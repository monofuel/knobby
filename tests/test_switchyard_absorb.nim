import
  std/[atomics, json, locks, nativesockets, net, strutils, unittest],
  knobby/[controls_state, ipc, switchyard_absorb]

type
  RecordedRequest = object
    httpMethod: string
    contentType: string
    body: string
  MockState = object
    enabled: bool
    fastEnabled: bool
    fastState: string
    inFlight: int
    maxInFlight: int
    pinnedSessions: int
    statusCode: int
    requests: seq[RecordedRequest]

var
  mockLock: Lock
  mockState {.guard: mockLock.}: MockState
  mockStop: Atomic[bool]

initLock(mockLock)

proc renderMockJson(st: MockState): string =
  ## Format the mock Switchyard fast-absorb JSON response.
  let isActive = st.enabled and st.fastEnabled and st.fastState == "ready"
  $(%*{
    "enabled": st.enabled,
    "fastEnabled": st.fastEnabled,
    "absorbLocal": st.enabled,
    "fastState": st.fastState,
    "state": st.fastState,
    "active": isActive,
    "provider": "hippo-high-steel",
    "inFlight": st.inFlight,
    "maxInFlight": st.maxInFlight,
    "pinnedSessions": st.pinnedSessions,
    "updatedAt": 1798180509.1355379
  })

proc handleMockClient(client: Socket) =
  ## Serve one bounded HTTP/1.1 GET or POST request for the local Switchyard test server.
  defer: client.close()
  var requestLine = ""
  try:
    client.readLine(requestLine, timeout = 1000)
  except TimeoutError, OSError:
    return
  if requestLine.len == 0: return
  let
    parts = requestLine.split(' ')
    httpMethod = if parts.len > 0: parts[0] else: ""
  var
    contentLength = 0
    contentType = ""
  while true:
    var header = ""
    client.readLine(header, timeout = 1000)
    if header.len == 0 or header == "\r\L": break
    let colon = header.find(':')
    if colon > 0:
      let
        key = header[0 ..< colon].strip().toLowerAscii()
        val = header[colon + 1 .. ^1].strip()
      if key == "content-length":
        contentLength = parseInt(val)
      elif key == "content-type":
        contentType = val
  var body = ""
  if contentLength > 0:
    body = newString(contentLength)
    var got = 0
    while got < contentLength:
      let n = client.recv(addr body[got], contentLength - got, timeout = 1000)
      if n <= 0: break
      got += n
    body.setLen(got)

  var
    code = 200
    responseBody = ""
  {.cast(gcsafe).}:
    withLock mockLock:
      var rec: RecordedRequest
      deepCopy(rec, RecordedRequest(
        httpMethod: httpMethod,
        contentType: contentType,
        body: body
      ))
      mockState.requests.add(rec)
      code = mockState.statusCode
      if code == 200:
        if httpMethod == "POST":
          let parsed = parseJson(body)
          mockState.enabled = parsed["enabled"].getBool()
          if not mockState.enabled:
            mockState.pinnedSessions = 0
        responseBody = renderMockJson(mockState)
      else:
        responseBody = """{"error":"simulated failure"}"""
  let
    statusText = if code == 200: "200 OK" else: "500 Internal Server Error"
    reply = "HTTP/1.1 " & statusText & "\r\n" &
      "Content-Type: application/json\r\n" &
      "Cache-Control: no-store\r\n" &
      "Content-Length: " & $responseBody.len & "\r\n" &
      "Connection: close\r\n\r\n" & responseBody
  client.send(reply)

proc runMockServer(server: Socket) {.thread.} =
  ## Accept local test HTTP requests until mockStop is asserted.
  while not mockStop.load():
    var readable = @[server.getFd()]
    if selectRead(readable, 50) <= 0: continue
    var client: Socket
    try:
      server.accept(client)
      handleMockClient(client)
    except OSError:
      if not mockStop.load(): continue

suite "Switchyard fast-absorb control":
  test "parses active, standby, off, and rejects malformed payloads":
    let onActive = parseFastAbsorbResponse("""{
      "enabled": true, "fastEnabled": true, "absorbLocal": true,
      "fastState": "ready", "state": "ready", "active": true,
      "inFlight": 2, "maxInFlight": 4, "pinnedSessions": 3
    }""")
    check onActive.state == active
    check onActive.enabled and onActive.active
    check onActive.inFlight == 2 and onActive.maxInFlight == 4 and onActive.pinnedSessions == 3

    for fastSt in ["offline", "loading", "draining", "disabled", "not_ready"]:
      let stby = parseFastAbsorbResponse("""{
        "enabled": true, "fastEnabled": true, "fastState": """" & fastSt & """", "active": false
      }""")
      check stby.state == standby
      check stby.enabled and not stby.active
      check stby.fastState == fastSt

    let offSnap = parseFastAbsorbResponse("""{
      "enabled": false, "fastEnabled": true, "fastState": "ready", "active": false
    }""")
    check offSnap.state == off
    check not offSnap.enabled

    expect(ValueError):
      discard parseFastAbsorbResponse("""{"fastState":"ready"}""")

  test "state machine toggles OFF, active ON, and standby ON while blocking error presses":
    var ctrl: FastAbsorbControl
    check ctrl.face(100) == "unavailable"
    ctrl.press(100)
    check not ctrl.queued

    ctrl.observe(FastAbsorbSnapshot(state: off, enabled: false, fastState: "ready"), 100)
    check ctrl.face(100) == "off"
    ctrl.press(101)
    check ctrl.queued and ctrl.targetEnabled
    check ctrl.face(101) == "running"
    ctrl.queued = false
    ctrl.observe(FastAbsorbSnapshot(state: active, enabled: true, active: true, fastState: "ready"), 150)
    check ctrl.face(150) == "ready"

    ctrl.press(200)
    check ctrl.queued and not ctrl.targetEnabled
    check ctrl.face(200) == "running"
    ctrl.queued = false
    ctrl.observe(FastAbsorbSnapshot(state: off, enabled: false, fastState: "ready"), 250)
    check ctrl.face(250) == "off"

    # ON + waiting/unavailable (standby) renders as paused and still allows toggling OFF.
    ctrl.observe(FastAbsorbSnapshot(state: standby, enabled: true, active: false, fastState: "offline"), 300)
    check ctrl.face(300) == "paused"
    ctrl.press(301)
    check ctrl.queued and not ctrl.targetEnabled
    check ctrl.face(301) == "running"

    # Error immediately exits pending state to unavailable.
    ctrl.queued = false
    ctrl.observe(FastAbsorbSnapshot(state: unknown, error: "connection refused"), 320)
    check ctrl.face(320) == "unavailable"
    ctrl.press(321)
    check not ctrl.queued

    # Stale observations become unavailable and refuse presses.
    ctrl.observe(FastAbsorbSnapshot(state: active, enabled: true, active: true, fastState: "ready"), 400)
    check ctrl.face(400) == "ready"
    check ctrl.face(400 + FreshMs + 1) == "unavailable"
    ctrl.press(400 + FreshMs + 1)
    check not ctrl.queued

  test "transient poll failures hold last good state until sustained failures, then recover":
    var ctrl: FastAbsorbControl
    let good = FastAbsorbSnapshot(state: active, enabled: true, active: true, fastState: "ready")
    let transientErr = FastAbsorbSnapshot(state: unknown, error: "curl timeout")

    ctrl.observe(good, 1000)
    check ctrl.face(1000) == "ready"
    check ctrl.consecutiveFailures == 0

    # Transient single and double failures hold ON without flickering to ERR.
    ctrl.observe(transientErr, 6000)
    check ctrl.consecutiveFailures == 1
    check ctrl.face(6000) == "ready"
    check ctrl.observedAt == 1000
    check ctrl.lastAttemptAt == 6000

    ctrl.observe(transientErr, 8000)
    check ctrl.consecutiveFailures == 2
    check ctrl.face(8000) == "ready"

    # A single recovery resets consecutive failure count so a later blip does not trip ERR.
    ctrl.observe(good, 10_000)
    check ctrl.consecutiveFailures == 0
    check ctrl.face(10_000) == "ready"

    ctrl.observe(transientErr, 15_000)
    check ctrl.consecutiveFailures == 1
    check ctrl.face(15_000) == "ready"

    # Reaching MaxTransientFailures (3) transitions to ERR cleanly.
    ctrl.observe(transientErr, 17_000)
    check ctrl.consecutiveFailures == 2
    check ctrl.face(17_000) == "ready"
    ctrl.observe(transientErr, 19_000)
    check ctrl.consecutiveFailures == 3
    check ctrl.face(19_000) == "unavailable"
    check ctrl.observed.error == "curl timeout"

    # Sustained outage recovers immediately on the first healthy poll.
    ctrl.observe(good, 21_000)
    check ctrl.consecutiveFailures == 0
    check ctrl.face(21_000) == "ready"

  test "real curl GET and idempotent POST work against a local mock HTTP server":
    let server = newSocket()
    server.setSockOpt(OptReuseAddr, true)
    server.bindAddr(Port(0), "127.0.0.1")
    server.listen()
    let
      (_, port) = server.getLocalAddr()
      url = "http://127.0.0.1:" & $uint16(port) & "/observability/v1/fast-absorb"
    withLock mockLock:
      mockState = MockState(
        enabled: true,
        fastEnabled: true,
        fastState: "ready",
        inFlight: 1,
        maxInFlight: 4,
        pinnedSessions: 3,
        statusCode: 200,
        requests: @[]
      )
    mockStop.store(false)
    var serverThread: Thread[Socket]
    createThread(serverThread, runMockServer, server)
    defer:
      mockStop.store(true)
      joinThread(serverThread)
      server.close()

    # Initial GET observes active ON.
    let future = monotonicMs() + 20_000
    pollFastAbsorb(true, url = url, now = future)
    let st1 = fastAbsorbStatus()
    check st1["state"].getStr() == "ready"
    check st1["enabled"].getBool()
    check st1["active"].getBool()
    check st1["pinnedSessions"].getInt() == 3
    check controlVisualState("switchyardFastAbsorb", readControlStatus()) == "ready"
    check "1/4 in-flight, 3 pinned" in controlStatusDescription("switchyardFastAbsorb", readControlStatus())

    # Pressing ON queues explicit POST {"enabled":false} and clears pins.
    requestFastAbsorb()
    check fastAbsorbStatus()["state"].getStr() == "running"
    pollFastAbsorb(false, url = url)
    let st2 = fastAbsorbStatus()
    check st2["state"].getStr() == "off"
    check not st2["enabled"].getBool()
    check st2["pinnedSessions"].getInt() == 0
    check controlVisualState("switchyardFastAbsorb", readControlStatus()) == ""

    # Enabling while fastState is loading lands in standby ("paused") and still toggles OFF.
    withLock mockLock:
      mockState.fastState = "loading"
    requestFastAbsorb()
    check fastAbsorbStatus()["state"].getStr() == "running"
    pollFastAbsorb(false, url = url)
    let st3 = fastAbsorbStatus()
    check st3["state"].getStr() == "paused"
    check st3["enabled"].getBool() and not st3["active"].getBool()
    check controlVisualState("switchyardFastAbsorb", readControlStatus()) == "paused"
    check "waiting: high-steel loading" in controlStatusDescription("switchyardFastAbsorb", readControlStatus())

    requestFastAbsorb()
    pollFastAbsorb(false, url = url)
    check fastAbsorbStatus()["state"].getStr() == "off"

    # Single transient HTTP 500 holds last good state; 3 consecutive failures show unavailable and block presses.
    withLock mockLock:
      mockState.statusCode = 500
    let baseNow = monotonicMs() + 40_000
    pollFastAbsorb(true, url = url, now = baseNow)
    check fastAbsorbStatus()["state"].getStr() == "off"
    pollFastAbsorb(true, url = url, now = baseNow + 3_000)
    check fastAbsorbStatus()["state"].getStr() == "off"
    pollFastAbsorb(true, url = url, now = baseNow + 6_000)
    let stErr = fastAbsorbStatus()
    check stErr["state"].getStr() == "unavailable"
    check stErr["error"].getStr().len > 0
    check controlVisualState("switchyardFastAbsorb", readControlStatus()) == "unavailable"
    check "unavailable:" in controlStatusDescription("switchyardFastAbsorb", readControlStatus())
    requestFastAbsorb()
    pollFastAbsorb(false, url = url)

    # First healthy GET after outage recovers immediately.
    withLock mockLock:
      mockState.statusCode = 200
      mockState.enabled = true
      mockState.fastState = "ready"
    pollFastAbsorb(true, url = url, now = baseNow + 9_000)
    check fastAbsorbStatus()["state"].getStr() == "ready"

    withLock mockLock:
      # Expect: 1 initial GET, 3 explicit POSTs (false, true, false), 3 error GETs, 0 POSTs while ERR, 1 recovery GET.
      check mockState.requests.len == 8
      check mockState.requests[0].httpMethod == "GET"
      check mockState.requests[1].httpMethod == "POST"
      check mockState.requests[1].contentType == "application/json"
      check mockState.requests[1].body == """{"enabled":false}"""
      check mockState.requests[2].httpMethod == "POST"
      check mockState.requests[2].body == """{"enabled":true}"""
      check mockState.requests[3].httpMethod == "POST"
      check mockState.requests[3].body == """{"enabled":false}"""
      check mockState.requests[4].httpMethod == "GET"
      check mockState.requests[5].httpMethod == "GET"
      check mockState.requests[6].httpMethod == "GET"
      check mockState.requests[7].httpMethod == "GET"
