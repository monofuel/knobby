import
  std/[json, locks, osproc, posix, strutils],
  ./[common, ipc]

type
  AfterDarkState* = enum
    unknown, off, loading, ready
  AfterDarkProbeCmd* = proc (command: string, args: seq[string],
    timeoutMs: int): tuple[output, stderr: string, exitCode: int] {.gcsafe.}
  AfterDarkTriggerCmd* = proc (command: string, args: seq[string]) {.gcsafe.}
  AfterDarkSnapshot* = object
    state*: AfterDarkState
    error*: string
  AfterDarkControl* = object
    observed*: AfterDarkSnapshot
    observedAt*, lastAttemptAt*, deadline*: int64
    consecutiveFailures*: int
    target*: AfterDarkState
    queued*: bool

const
  AfterDarkHost* = "10.11.2.22"
  AfterDarkSshTarget* = "monofuel@" & AfterDarkHost
  AfterDarkHealthUrl* = "http://" & AfterDarkHost & ":1237/health"
  AfterDarkStartScript* = "~/bin/after-dark-start"
  AfterDarkStopScript* = "~/bin/after-dark-stop"
  SshArgs = @["-n", "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes",
    "-o", "ConnectTimeout=5", AfterDarkSshTarget]
  HttpTimeoutMs = 4500
  CurlConnectTimeout = "2"
  CurlMaxTime = "3"
  FreshMs* = 30_000
  StartPendingMs = 120_000
  StopPendingMs = 45_000
  PollMs = 5_000
  RetryPollMs = 2_000
  TransitionMs = 1_500
  MaxTransientFailures* = 3

var
  lock: Lock
  control {.guard: lock.}: AfterDarkControl

initLock(lock)

proc spawnDetachedSsh*(command: string, args: seq[string]) {.gcsafe.} =
  ## Fire a non-interactive SSH trigger without blocking HTTP polling or holding spawnLock across I/O.
  let process = spawnCommand(command, args, {poUsePath, poDaemon})
  close(process)

proc parseAfterDarkHealth*(output, stderrText: string, exitCode: int): AfterDarkSnapshot =
  ## Classify Azem :1237 /health curl output: 200=ready, 503=loading, exit 7=off, else unknown.
  if exitCode == 7:
    return AfterDarkSnapshot(state: off)
  if exitCode != 0:
    let detail = stderrText.strip()
    return AfterDarkSnapshot(state: unknown,
      error: if detail.len > 0: detail else: "curl exit " & $exitCode)
  let
    trimmed = output.strip(leading = false, trailing = true)
    splitAt = trimmed.rfind('\n')
    codeText = (if splitAt >= 0: trimmed[splitAt + 1 .. ^1] else: trimmed).strip()
    body = if splitAt >= 0: trimmed[0 ..< splitAt].strip() else: ""
  if codeText == "503":
    return AfterDarkSnapshot(state: loading)
  if codeText == "200":
    if body.len > 0:
      try:
        let node = parseJson(body)
        if node.kind == JObject:
          let st = node{"state"}.getStr()
          if st in ["loading", "draining"]:
            return AfterDarkSnapshot(state: loading)
      except JsonParsingError:
        discard
    return AfterDarkSnapshot(state: ready)
  result = AfterDarkSnapshot(state: unknown, error: "HTTP " & (if codeText.len > 0: codeText else: "invalid"))

proc probeAfterDark*(run: AfterDarkProbeCmd = runCommandTimed,
    url = AfterDarkHealthUrl): AfterDarkSnapshot =
  ## Poll Azem :1237 /health over HTTP without SSH.
  let res = run("curl",
    @["-sS", "--noproxy", "*", "--connect-timeout", CurlConnectTimeout, "--max-time", CurlMaxTime,
      "-w", "\n%{http_code}", url],
    HttpTimeoutMs)
  result = parseAfterDarkHealth(res.output, res.stderr, res.exitCode)

proc triggerAfterDark*(target: AfterDarkState, trigger: AfterDarkTriggerCmd = spawnDetachedSsh) =
  ## Launch Azem's flock-guarded after-dark-start or after-dark-stop script over non-interactive SSH.
  let script = if target == ready: AfterDarkStartScript else: AfterDarkStopScript
  trigger("ssh", SshArgs & @[script])

proc face*(state: AfterDarkControl, now: int64): string =
  ## Return the Deck visual state key, showing immediate amber pending feedback on presses.
  if state.queued or now < state.deadline: return "running"
  if state.observedAt == 0 or now - state.observedAt > FreshMs: return "unavailable"
  case state.observed.state
  of ready: "ready"
  of loading: "running"
  of off: "off"
  of unknown: "unavailable"

proc press*(state: var AfterDarkControl, now: int64) =
  ## Queue an explicit start or stop only when observed clearly ON or OFF.
  case state.face(now)
  of "ready":
    state.target = off
    state.deadline = now + StopPendingMs
  of "off":
    state.target = ready
    state.deadline = now + StartPendingMs
  else: return
  state.queued = true

proc observe*(state: var AfterDarkControl, snapshot: AfterDarkSnapshot, now: int64) =
  ## Reconcile observations and debounce transient HTTP blips while holding last known good state.
  state.lastAttemptAt = now
  if snapshot.state != unknown:
    state.observed = snapshot
    state.observedAt = now
    state.consecutiveFailures = 0
    if snapshot.state == state.target or now >= state.deadline:
      state.deadline = 0
    return
  inc state.consecutiveFailures
  let hasFreshGood = state.observed.state != unknown and state.observedAt > 0 and
    now - state.observedAt <= FreshMs
  if hasFreshGood and state.consecutiveFailures < MaxTransientFailures:
    return
  state.observed = snapshot
  state.observedAt = now
  state.deadline = 0

proc requestAfterDark*() {.gcsafe.} =
  ## Queue an After Dark start or stop without blocking the Deck input thread.
  {.cast(gcsafe).}:
    withLock lock:
      control.press(monotonicMs())

proc afterDarkStatus*(): JsonNode {.gcsafe.} =
  ## Return a snapshot of Azem After Dark :1237 status for the Deck, VR overlay, and editor.
  let now = monotonicMs()
  var
    visual: string
    obs: AfterDarkSnapshot
    stale: bool
  {.cast(gcsafe).}:
    withLock lock:
      visual = control.face(now)
      deepCopy(obs, control.observed)
      stale = control.observedAt == 0 or now - control.observedAt > FreshMs
  let errorText = if obs.error.len > 0: obs.error
    elif stale and visual == "unavailable": "Waiting for Azem :1237 health"
    else: ""
  result = %*{
    "state": visual,
    "observation": $obs.state,
    "error": errorText
  }

proc pollAfterDark*(visible: bool, run: AfterDarkProbeCmd = runCommandTimed,
    trigger: AfterDarkTriggerCmd = spawnDetachedSsh, url = AfterDarkHealthUrl,
    now = monotonicMs()) {.gcsafe.} =
  ## Consume queued start/stop presses once and poll :1237 /health when visible or transitioning.
  var target = unknown
  {.cast(gcsafe).}:
    withLock lock:
      if control.queued:
        target = control.target
        control.queued = false
      else:
        let
          pending = control.deadline != 0
          transitioning = pending or control.observed.state == loading
          interval = if transitioning: TransitionMs
            elif control.consecutiveFailures > 0: RetryPollMs
            else: PollMs
        if not visible and not pending: return
        if control.lastAttemptAt != 0 and now - control.lastAttemptAt < interval: return
  var snapshot = AfterDarkSnapshot(state: unknown)
  try:
    if target != unknown:
      triggerAfterDark(target, trigger)
    snapshot = probeAfterDark(run, url)
  except OSError, IOError:
    let msg = getCurrentExceptionMsg()
    snapshot.error = msg
    if target != unknown: echo "After Dark command failed: ", msg
  {.cast(gcsafe).}:
    withLock lock:
      if not control.queued:
        var owned: AfterDarkSnapshot
        deepCopy(owned, snapshot)
        control.observe(owned, monotonicMs())
