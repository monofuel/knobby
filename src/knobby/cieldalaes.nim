import
  std/[json, locks, strutils],
  ./[common, ipc]

type
  CielState* = enum
    unknown, battery, stopped, loading, draining, ready, failed, noListener
  CielCommand* = proc (command: string, args: seq[string], timeoutMs: int): string {.gcsafe.}
  CielControl* = object
    observed*: CielState
    observedAt*, deadline*: int64
    target*: CielState
    queued*: bool

const
  Host = "10.11.2.21"
  Unit = "hippo-leap-cieldalaes.service"
  Power = "/sys/class/power_supply/ACAD/online"
  SshArgs = @["-n", "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes",
    "-o", "ConnectTimeout=2", "monofuel@" & Host]
  SshTimeout = 3500
  Inspect = "cat " & Power & " && systemctl --user show " & Unit & " -p LoadState -p ActiveState"
  FreshMs = 10_000
  PendingMs = 60_000
  PollMs = 5000
  TransitionMs = 1500

var
  lock: Lock
  control {.guard: lock.}: CielControl

initLock(lock)

proc probeCiel*(run: CielCommand = runAudioCommand): CielState =
  ## Require independent power and unit evidence even when the health endpoint responds.
  let lines = run("ssh", SshArgs & Inspect, SshTimeout).strip().splitLines()
  if lines.len == 0: return unknown
  if lines[0] == "0": return battery
  if lines[0] != "1" or "LoadState=loaded" notin lines: return unknown
  if "ActiveState=inactive" in lines: return stopped
  if "ActiveState=failed" in lines: return failed
  if "ActiveState=deactivating" in lines: return draining
  if "ActiveState=activating" in lines: return loading
  if "ActiveState=active" notin lines: return unknown
  # The model can load before the HTTP listener is bound. Keep a pending start amber.
  var body: string
  try:
    body = run("curl", @["-sS", "--noproxy", "*", "--max-time", "1",
      "http://" & Host & ":1235/health"], 1200)
  except OSError:
    return noListener
  let health = parseJson(body)
  case health{"state"}.getStr()
  of "ready":
    if health{"status"}.getStr() == "ok" and health{"loaded"}.getBool(): return ready
  of "loading": return loading
  of "draining": return draining
  else: return unknown

proc changeCiel*(target: CielState, run: CielCommand = runAudioCommand) =
  ## Compare the requested direction again on the host, never reverse a stale press.
  let
    start = target == ready
    expected = if start: "inactive" else: "active"
    operation = if start: "start" else: "stop"
    command = "test \"$(systemctl --user show -p ActiveState --value " & Unit &
      ")\" = " & expected & " && test \"$(cat " & Power &
      ")\" = 1 && systemctl --user --no-block " & operation & " " & Unit
  discard run("ssh", SshArgs & command, SshTimeout)

proc face*(state: CielControl, now: int64): string =
  ## Suppress stale observations and show pending feedback in both directions.
  if state.queued or now < state.deadline: return "running"
  if now - state.observedAt > FreshMs: return "unavailable"
  case state.observed
  of ready: "ready"
  of stopped: "off"
  of loading, draining: "running"
  else: "unavailable"

proc press*(state: var CielControl, now: int64) =
  ## Queue only a known, actionable direction with no operation in progress.
  case state.face(now)
  of "ready": state.target = stopped
  of "off": state.target = ready
  else: return
  state.queued = true
  state.deadline = now + PendingMs

proc requestCieldalaes*() =
  ## Leave all network activity on the service worker.
  withLock lock:
    control.press(monotonicMs())

proc cieldalaesStatus*(): JsonNode =
  ## Return a small snapshot for both the Deck and editor.
  withLock lock:
    result = %*{"state": control.face(monotonicMs()), "observation": $control.observed}

proc observe*(state: var CielControl, value: CielState, now: int64) =
  ## End pending feedback on confirmation, loss of authority, or timeout.
  state.observed = value
  state.observedAt = now
  if value == state.target or value in {unknown, battery, failed} or now >= state.deadline:
    state.deadline = 0

proc pollCieldalaes*(visible: bool, run: CielCommand = runAudioCommand, now = monotonicMs()) =
  ## One worker consumes each press once and polls only visible or pending controls.
  var target = unknown
  withLock lock:
    if control.queued:
      target = control.target
      control.queued = false
    else:
      let
        pending = control.deadline != 0
        interval = if pending or control.observed in {loading, draining}: TransitionMs else: PollMs
      if not visible and not pending: return
      if control.observedAt != 0 and now - control.observedAt < interval: return
  var value = unknown
  try:
    if target != unknown: changeCiel(target, run)
    value = probeCiel(run)
  except OSError, JsonParsingError:
    if target != unknown: echo "Cieldalaes command or readback failed: ", getCurrentExceptionMsg()
  withLock lock:
    if not control.queued: control.observe(value, monotonicMs())
