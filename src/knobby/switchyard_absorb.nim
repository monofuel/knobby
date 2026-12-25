import
  std/[json, locks],
  ./[common, ipc]

type
  FastAbsorbState* = enum
    unknown, off, standby, active
  FastAbsorbCommand* = proc (command: string, args: seq[string], timeoutMs: int): string {.gcsafe.}
  FastAbsorbSnapshot* = object
    state*: FastAbsorbState
    enabled*: bool
    fastEnabled*: bool
    active*: bool
    fastState*: string
    inFlight*: int
    maxInFlight*: int
    pinnedSessions*: int
    error*: string
  FastAbsorbControl* = object
    observed*: FastAbsorbSnapshot
    observedAt*, deadline*: int64
    targetEnabled*: bool
    queued*: bool

const
  SwitchyardFastAbsorbUrl* = "https://switchyard.mle.monofuel.dev/observability/v1/fast-absorb"
  HttpTimeoutMs = 3000
  CurlMaxTime = "2"
  FreshMs = 15_000
  PendingMs = 10_000
  PollMs = 5_000
  TransitionMs = 1_000

var
  lock: Lock
  control {.guard: lock.}: FastAbsorbControl

initLock(lock)

proc parseFastAbsorbResponse*(body: string): FastAbsorbSnapshot =
  ## Parse a Switchyard fast-absorb JSON payload into an explicit observed state.
  let node = parseJson(body)
  if node.kind != JObject:
    raise newException(ValueError, "Fast-absorb response is not a JSON object.")
  let enabledNode = node{"enabled"}
  if enabledNode.isNil or enabledNode.kind != JBool:
    raise newException(ValueError, "Fast-absorb response is missing boolean enabled.")
  let
    enabled = enabledNode.getBool()
    fastEnabled = node{"fastEnabled"}.getBool(false)
    fastState = node{"fastState"}.getStr(node{"state"}.getStr("unknown"))
    activeNode = node{"active"}
    isActive = if not activeNode.isNil and activeNode.kind == JBool:
        activeNode.getBool()
      else:
        enabled and fastEnabled and fastState == "ready"
    state = if not enabled: off
      elif isActive: active
      else: standby
  result = FastAbsorbSnapshot(
    state: state,
    enabled: enabled,
    fastEnabled: fastEnabled,
    active: isActive,
    fastState: fastState,
    inFlight: node{"inFlight"}.getInt(0),
    maxInFlight: node{"maxInFlight"}.getInt(0),
    pinnedSessions: node{"pinnedSessions"}.getInt(0),
    error: ""
  )

proc probeFastAbsorb*(run: FastAbsorbCommand = runAudioCommand,
    url = SwitchyardFastAbsorbUrl): FastAbsorbSnapshot =
  ## Query Switchyard fast-absorb state via a bounded GET request.
  let body = run("curl",
    @["-fsS", "--max-time", CurlMaxTime, "-H", "Accept: application/json", url],
    HttpTimeoutMs)
  result = parseFastAbsorbResponse(body)

proc setFastAbsorb*(enabled: bool, run: FastAbsorbCommand = runAudioCommand,
    url = SwitchyardFastAbsorbUrl): FastAbsorbSnapshot =
  ## Send an explicit idempotent POST to enable or disable Switchyard fast-absorb.
  let
    payload = if enabled: """{"enabled":true}""" else: """{"enabled":false}"""
    body = run("curl",
      @["-fsS", "--max-time", CurlMaxTime, "-X", "POST",
        "-H", "Content-Type: application/json", "-H", "Accept: application/json",
        "--data-raw", payload, url],
      HttpTimeoutMs)
  result = parseFastAbsorbResponse(body)

proc face*(state: FastAbsorbControl, now: int64): string =
  ## Return the visual state key, showing immediate amber pending feedback on presses.
  if state.queued or now < state.deadline: return "running"
  if state.observedAt == 0 or now - state.observedAt > FreshMs: return "unavailable"
  case state.observed.state
  of active: "ready"
  of standby: "paused"
  of off: "off"
  of unknown: "unavailable"

proc press*(state: var FastAbsorbControl, now: int64) =
  ## Queue an explicit target direction when observed ON (active or standby) or OFF.
  case state.face(now)
  of "ready", "paused": state.targetEnabled = false
  of "off": state.targetEnabled = true
  else: return
  state.queued = true
  state.deadline = now + PendingMs

proc observe*(state: var FastAbsorbControl, snapshot: FastAbsorbSnapshot, now: int64) =
  ## Reconcile pending feedback once the target state is confirmed, an error occurs, or timeout expires.
  state.observed = snapshot
  state.observedAt = now
  if snapshot.state == unknown or snapshot.enabled == state.targetEnabled or now >= state.deadline:
    state.deadline = 0

proc requestFastAbsorb*() {.gcsafe.} =
  ## Queue a Switchyard fast-absorb toggle without performing network I/O on the input thread.
  {.cast(gcsafe).}:
    withLock lock:
      control.press(monotonicMs())

proc fastAbsorbStatus*(): JsonNode {.gcsafe.} =
  ## Return a snapshot of Switchyard fast-absorb state for the Deck, VR overlay, and editor.
  let now = monotonicMs()
  var
    visual: string
    obs: FastAbsorbSnapshot
    stale: bool
  {.cast(gcsafe).}:
    withLock lock:
      visual = control.face(now)
      deepCopy(obs, control.observed)
      stale = control.observedAt == 0 or now - control.observedAt > FreshMs
  let errorText = if obs.error.len > 0: obs.error
    elif stale and visual == "unavailable": "Waiting for Switchyard status"
    else: ""
  result = %*{
    "state": visual,
    "observation": $obs.state,
    "enabled": obs.enabled,
    "fastEnabled": obs.fastEnabled,
    "active": obs.active,
    "fastState": obs.fastState,
    "inFlight": obs.inFlight,
    "maxInFlight": obs.maxInFlight,
    "pinnedSessions": obs.pinnedSessions,
    "error": errorText
  }

proc pollFastAbsorb*(visible: bool, run: FastAbsorbCommand = runAudioCommand,
    url = SwitchyardFastAbsorbUrl, now = monotonicMs()) {.gcsafe.} =
  ## Consume queued toggles once and poll Switchyard only when visible or pending.
  var
    hasToggle = false
    targetEnabled = false
  {.cast(gcsafe).}:
    withLock lock:
      if control.queued:
        hasToggle = true
        targetEnabled = control.targetEnabled
        control.queued = false
      else:
        let
          pending = control.deadline != 0
          interval = if pending: TransitionMs else: PollMs
        if not visible and not pending: return
        if control.observedAt != 0 and now - control.observedAt < interval: return
  var snapshot = FastAbsorbSnapshot(state: unknown)
  try:
    snapshot = if hasToggle: setFastAbsorb(targetEnabled, run, url)
      else: probeFastAbsorb(run, url)
  except OSError, ValueError, JsonParsingError:
    let msg = getCurrentExceptionMsg()
    snapshot.error = msg
    if hasToggle: echo "Switchyard fast-absorb command failed: ", msg
  {.cast(gcsafe).}:
    withLock lock:
      if not control.queued:
        var owned: FastAbsorbSnapshot
        deepCopy(owned, snapshot)
        control.observe(owned, monotonicMs())
