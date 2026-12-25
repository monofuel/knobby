import
  std/[json, locks, monotimes, times],
  ./[after_dark, audio_status, cieldalaes, discord_calls, obs_state, switchyard_absorb]

type
  PendingTransition* = enum
    ## Pending user-initiated toggle transition shown immediately until polling observes the target state.
    ptNone, ptStarting, ptStopping
  MicObservation* = object
    ## Counts from the newest audio worker observation of real microphones.
    observed*: bool
    total*, muted*: int
    error*: string
    observedMs*: int64
    updatedMs*: int64
  DiscordObservation* = object
    ## The Discord worker's newest view of its RPC link and voice settings.
    published*: bool
    connected*, running*: bool
    muteKnown*, muted*, deafKnown*, deafened*: bool
    error*: string
    observedMs*: int64
    updatedMs*: int64
  HippoTurboObservation* = object
    ## The HippoLeap worker's newest view of high-steel's local turbo inference service.
    observed*: bool
    serviceActive*, serviceActivating*, ready*, draining*, blockedByComfy*, blockedByVr*: bool
    pending*: PendingTransition
    pendingUntilMs*: int64
    error*: string
    observedMs*: int64
    updatedMs*: int64
  ComfyInstanceObservation* = object
    ## Observed state of one ComfyUI instance on high-steel or Azem.
    observed*: bool
    running*, ready*, blockedByTurbo*, locked*: bool
    pending*: PendingTransition
    pendingUntilMs*: int64
    error*: string
    observedMs*: int64
    updatedMs*: int64
  ComfyObservation* = object
    ## Combined status of the four Monolab ComfyUI instances.
    rachaHighSteel*: ComfyInstanceObservation
    rachaAzem*: ComfyInstanceObservation
    monofuelHighSteel*: ComfyInstanceObservation
    monofuelAzem*: ComfyInstanceObservation

  RachaDesktopObservation* = object
    ## Live process observation for Racha Desktop on high-steel.
    observed*: bool
    running*: bool
    pending*: PendingTransition
    pendingUntilMs*: int64
    error*: string
    observedMs*: int64
    updatedMs*: int64

  RachaGardenObservation* = object
    ## Live process observation for the 3-monitor Japanese garden wallpaper on high-steel.
    observed*: bool
    running*: bool
    pending*: PendingTransition
    pendingUntilMs*: int64
    error*: string
    observedMs*: int64
    updatedMs*: int64

  SteamVrObservation* = object
    ## Live process observation for SteamVR on high-steel.
    observed*: bool
    running*: bool
    pending*: PendingTransition
    pendingUntilMs*: int64
    error*: string
    observedMs*: int64
    updatedMs*: int64

  FfxivMcpObservation* = object
    ## Live systemd service observation for ffxiv-mcp.service on high-steel.
    observed*: bool
    running*: bool
    pending*: PendingTransition
    pendingUntilMs*: int64
    error*: string
    observedMs*: int64
    updatedMs*: int64

const
  ControlActionKinds* = ["microphones", "discord", "discordDeafen", "openDiscord",
    "discordAcceptVoice", "discordAcceptVideo", "hippoTurbo", "hippoCieldalaes",
    "switchyardFastAbsorb", "afterDark",
    "comfyRachaHighSteel", "comfyRachaAzem", "comfyMonofuelHighSteel", "comfyMonofuelAzem",
    "rachaDesktop", "rachaGarden", "steamVr", "ffxivMcp"]
  ControlStaleMs* = 4000
  ComfyPendingWindowMs* = 60_000'i64
  HippoTurboPendingWindowMs* = 60_000'i64
  RachaDesktopPendingWindowMs* = 20_000'i64
  RachaGardenPendingWindowMs* = 20_000'i64
  SteamVrPendingWindowMs* = 30_000'i64
  FfxivMcpPendingWindowMs* = 15_000'i64
  LiveState* = "live"
  MutedMicState* = "muted"
  MixedState* = "mixed"
  UnavailableControlState* = "unavailable"
  ReadyState* = "ready"
  DeafenedVisual = "deafened"
  MutedVisual = "muted"
  MixedVisual = "mixed"
  UnavailableVisual = "unavailable"
  PausedVisual = "paused"
  RunningVisual = "running"
  ReadyVisual = "ready"
  BaseVisual = ""
  ObsKind = "obs"

var
  controlsLock: Lock
  micShared {.guard: controlsLock.}: MicObservation
  discordShared {.guard: controlsLock.}: DiscordObservation
  hippoTurboShared {.guard: controlsLock.}: HippoTurboObservation
  comfyShared {.guard: controlsLock.}: ComfyObservation
  rachaDesktopShared {.guard: controlsLock.}: RachaDesktopObservation
  rachaGardenShared {.guard: controlsLock.}: RachaGardenObservation
  steamVrShared {.guard: controlsLock.}: SteamVrObservation
  ffxivMcpShared {.guard: controlsLock.}: FfxivMcpObservation

initLock(controlsLock)

proc controlClockMs*(): int64 =
  ## Return the monotonic millisecond clock used for control freshness.
  getMonoTime().ticks div 1_000_000

proc wallMs(): int64 =
  ## Return wall time for freshness timestamps shown to clients.
  int64(epochTime() * 1000)

proc micObservation*(microphones: openArray[AudioLevel], nowMs: int64): MicObservation =
  ## Summarize every real microphone's mute flag from one audio observation.
  result = MicObservation(observed: true, total: microphones.len, observedMs: nowMs,
    updatedMs: wallMs())
  for microphone in microphones:
    if microphone.muted: inc result.muted

proc observeMicrophones*(microphones: openArray[AudioLevel]) {.gcsafe.} =
  ## Publish the audio worker's newest microphone observation.
  let observation = micObservation(microphones, controlClockMs())
  {.cast(gcsafe).}:
    withLock controlsLock: deepCopy(micShared, observation)

proc observeMicrophoneFailure*(message: string) {.gcsafe.} =
  ## Publish an audio observation failure so stale mute counts are not shown as current.
  let observation = MicObservation(observed: true, error: message,
    observedMs: controlClockMs(), updatedMs: wallMs())
  {.cast(gcsafe).}:
    withLock controlsLock: deepCopy(micShared, observation)

proc publishDiscordObservation*(observation: DiscordObservation) {.gcsafe.} =
  ## Replace the shared Discord observation with the worker's newest copy.
  var copy = observation
  copy.published = true
  {.cast(gcsafe).}:
    withLock controlsLock: deepCopy(discordShared, copy)

proc reconcilePending*(prevPending: PendingTransition, prevUntilMs, nowMs: int64,
    targetReached: bool): tuple[pending: PendingTransition, untilMs: int64] =
  ## Keep an active pending transition until its target state is observed or its window expires.
  if prevPending == ptNone or targetReached or nowMs >= prevUntilMs:
    result = (ptNone, 0'i64)
  else:
    result = (prevPending, prevUntilMs)

proc markHippoTurboPending*(pending: PendingTransition, windowMs = HippoTurboPendingWindowMs) {.gcsafe.} =
  ## Mark high-steel HippoLeap Turbo as immediately pending a start or stop transition.
  let
    nowMono = controlClockMs()
    nowWall = wallMs()
  {.cast(gcsafe).}:
    withLock controlsLock:
      if not hippoTurboShared.observed:
        hippoTurboShared.observed = true
        hippoTurboShared.observedMs = nowMono
      hippoTurboShared.pending = pending
      hippoTurboShared.pendingUntilMs = if pending == ptNone: 0'i64 else: nowMono + windowMs
      hippoTurboShared.updatedMs = nowWall

proc markComfyPending*(action: string, pending: PendingTransition,
    windowMs = ComfyPendingWindowMs) {.gcsafe.} =
  ## Mark one ComfyUI toggle as immediately pending a start or stop transition.
  let
    nowMono = controlClockMs()
    nowWall = wallMs()
  {.cast(gcsafe).}:
    withLock controlsLock:
      let target =
        case action
        of "comfyRachaHighSteel": addr comfyShared.rachaHighSteel
        of "comfyRachaAzem": addr comfyShared.rachaAzem
        of "comfyMonofuelHighSteel": addr comfyShared.monofuelHighSteel
        of "comfyMonofuelAzem": addr comfyShared.monofuelAzem
        else: nil
      if not target.isNil:
        if not target[].observed:
          target[].observed = true
          target[].observedMs = nowMono
        target[].pending = pending
        target[].pendingUntilMs = if pending == ptNone: 0'i64 else: nowMono + windowMs
        target[].updatedMs = nowWall

proc comfyPending*(): bool {.gcsafe.} =
  ## Keep observing a pending toggle even after leaving its page.
  {.cast(gcsafe).}:
    withLock controlsLock:
      return comfyShared.rachaHighSteel.pending != ptNone or
        comfyShared.monofuelHighSteel.pending != ptNone or
        comfyShared.rachaAzem.pending != ptNone or comfyShared.monofuelAzem.pending != ptNone

proc comfyCachedRunning*(action: string): bool {.gcsafe.} =
  ## Report whether the last polled observation saw the given ComfyUI instance running or ready.
  {.cast(gcsafe).}:
    withLock controlsLock:
      case action
      of "comfyRachaHighSteel":
        result = comfyShared.rachaHighSteel.running or comfyShared.rachaHighSteel.ready
      of "comfyRachaAzem":
        result = comfyShared.rachaAzem.running or comfyShared.rachaAzem.ready
      of "comfyMonofuelHighSteel":
        result = comfyShared.monofuelHighSteel.running or comfyShared.monofuelHighSteel.ready
      of "comfyMonofuelAzem":
        result = comfyShared.monofuelAzem.running or comfyShared.monofuelAzem.ready
      else:
        result = false

proc markRachaDesktopPending*(pending: PendingTransition,
    windowMs = RachaDesktopPendingWindowMs) {.gcsafe.} =
  ## Mark Racha Desktop as immediately pending a start or stop transition.
  let
    nowMono = controlClockMs()
    nowWall = wallMs()
  {.cast(gcsafe).}:
    withLock controlsLock:
      if not rachaDesktopShared.observed:
        rachaDesktopShared.observed = true
        rachaDesktopShared.observedMs = nowMono
      rachaDesktopShared.pending = pending
      rachaDesktopShared.pendingUntilMs = if pending == ptNone: 0'i64 else: nowMono + windowMs
      rachaDesktopShared.updatedMs = nowWall

proc markRachaGardenPending*(pending: PendingTransition,
    windowMs = RachaGardenPendingWindowMs) {.gcsafe.} =
  ## Mark the Racha Japanese garden wallpaper as immediately pending a start or stop transition.
  let
    nowMono = controlClockMs()
    nowWall = wallMs()
  {.cast(gcsafe).}:
    withLock controlsLock:
      if not rachaGardenShared.observed:
        rachaGardenShared.observed = true
        rachaGardenShared.observedMs = nowMono
      rachaGardenShared.pending = pending
      rachaGardenShared.pendingUntilMs = if pending == ptNone: 0'i64 else: nowMono + windowMs
      rachaGardenShared.updatedMs = nowWall

proc markSteamVrPending*(pending: PendingTransition,
    windowMs = SteamVrPendingWindowMs) {.gcsafe.} =
  ## Mark SteamVR as immediately pending a start or stop transition.
  let
    nowMono = controlClockMs()
    nowWall = wallMs()
  {.cast(gcsafe).}:
    withLock controlsLock:
      if not steamVrShared.observed:
        steamVrShared.observed = true
        steamVrShared.observedMs = nowMono
      steamVrShared.pending = pending
      steamVrShared.pendingUntilMs = if pending == ptNone: 0'i64 else: nowMono + windowMs
      steamVrShared.updatedMs = nowWall

proc markFfxivMcpPending*(pending: PendingTransition,
    windowMs = FfxivMcpPendingWindowMs) {.gcsafe.} =
  ## Mark FFXIV MCP service as immediately pending a start or stop transition.
  let
    nowMono = controlClockMs()
    nowWall = wallMs()
  {.cast(gcsafe).}:
    withLock controlsLock:
      if not ffxivMcpShared.observed:
        ffxivMcpShared.observed = true
        ffxivMcpShared.observedMs = nowMono
      ffxivMcpShared.pending = pending
      ffxivMcpShared.pendingUntilMs = if pending == ptNone: 0'i64 else: nowMono + windowMs
      ffxivMcpShared.updatedMs = nowWall

proc shouldAutoStopHippoTurboForVr*(vrRunning, serviceActive, serviceActivating,
    draining, alreadyTriggered: bool): bool =
  ## Trigger one automatic HippoLeap Turbo drain/stop when VR starts while Turbo is active.
  vrRunning and (serviceActive or serviceActivating) and not draining and not alreadyTriggered

proc publishHippoTurboObservation*(serviceActive, serviceActivating, ready, draining: bool,
    error = "", blockedByComfy = false, blockedByVr = false) {.gcsafe.} =
  ## Replace the shared HippoLeap Turbo observation while reconciling any pending transition.
  let
    nowMono = controlClockMs()
    nowWall = wallMs()
  var observation = HippoTurboObservation(
    observed: true,
    serviceActive: serviceActive,
    serviceActivating: serviceActivating,
    ready: ready,
    draining: draining,
    blockedByComfy: blockedByComfy,
    blockedByVr: blockedByVr,
    error: error,
    observedMs: nowMono,
    updatedMs: nowWall)
  {.cast(gcsafe).}:
    withLock controlsLock:
      let targetReached =
        case hippoTurboShared.pending
        of ptNone: true
        of ptStarting:
          (ready and not draining) or error.len > 0 or
            (not serviceActive and not serviceActivating and (blockedByComfy or blockedByVr))
        of ptStopping:
          (not serviceActive and not serviceActivating and not draining) or error.len > 0
      let reconciled = reconcilePending(
        hippoTurboShared.pending, hippoTurboShared.pendingUntilMs, nowMono, targetReached)
      observation.pending = reconciled.pending
      observation.pendingUntilMs = reconciled.untilMs
      deepCopy(hippoTurboShared, observation)

proc reconcileComfyInstance(incoming: var ComfyInstanceObservation,
    previous: ComfyInstanceObservation, nowMono: int64) =
  ## Preserve a ComfyUI instance's pending start/stop flag until the target state is observed.
  let targetReached =
    case previous.pending
    of ptNone: true
    of ptStarting:
      incoming.ready or incoming.error.len > 0 or
        (not incoming.running and (incoming.blockedByTurbo or incoming.locked))
    of ptStopping:
      (not incoming.running and not incoming.ready) or incoming.error.len > 0
  let reconciled = reconcilePending(previous.pending, previous.pendingUntilMs, nowMono, targetReached)
  incoming.pending = reconciled.pending
  incoming.pendingUntilMs = reconciled.untilMs

proc publishComfyObservation*(observation: ComfyObservation) {.gcsafe.} =
  ## Replace the shared Monolab ComfyUI observation while reconciling any pending transitions.
  let
    nowMono = controlClockMs()
    nowWall = wallMs()
  var stamped = observation
  for entry in [addr stamped.rachaHighSteel, addr stamped.rachaAzem,
      addr stamped.monofuelHighSteel, addr stamped.monofuelAzem]:
    entry[].observed = true
    if entry[].observedMs == 0: entry[].observedMs = nowMono
    if entry[].updatedMs == 0: entry[].updatedMs = nowWall
  {.cast(gcsafe).}:
    withLock controlsLock:
      reconcileComfyInstance(stamped.rachaHighSteel, comfyShared.rachaHighSteel, nowMono)
      reconcileComfyInstance(stamped.rachaAzem, comfyShared.rachaAzem, nowMono)
      reconcileComfyInstance(stamped.monofuelHighSteel, comfyShared.monofuelHighSteel, nowMono)
      reconcileComfyInstance(stamped.monofuelAzem, comfyShared.monofuelAzem, nowMono)
      deepCopy(comfyShared, stamped)

proc publishRachaDesktopObservation*(running: bool, error = "") {.gcsafe.} =
  ## Replace the shared Racha Desktop observation while reconciling any pending transition.
  let
    nowMono = controlClockMs()
    nowWall = wallMs()
  var obs = RachaDesktopObservation(
    observed: true,
    running: running,
    error: error,
    observedMs: nowMono,
    updatedMs: nowWall
  )
  {.cast(gcsafe).}:
    withLock controlsLock:
      let targetReached =
        case rachaDesktopShared.pending
        of ptNone: true
        of ptStarting: running or error.len > 0
        of ptStopping: (not running) or error.len > 0
      let reconciled = reconcilePending(
        rachaDesktopShared.pending, rachaDesktopShared.pendingUntilMs, nowMono, targetReached)
      obs.pending = reconciled.pending
      obs.pendingUntilMs = reconciled.untilMs
      deepCopy(rachaDesktopShared, obs)

proc publishRachaGardenObservation*(running: bool, error = "") {.gcsafe.} =
  ## Replace the shared Racha Garden observation while reconciling any pending transition.
  let
    nowMono = controlClockMs()
    nowWall = wallMs()
  var obs = RachaGardenObservation(
    observed: true,
    running: running,
    error: error,
    observedMs: nowMono,
    updatedMs: nowWall
  )
  {.cast(gcsafe).}:
    withLock controlsLock:
      let targetReached =
        case rachaGardenShared.pending
        of ptNone: true
        of ptStarting: running or error.len > 0
        of ptStopping: (not running) or error.len > 0
      let reconciled = reconcilePending(
        rachaGardenShared.pending, rachaGardenShared.pendingUntilMs, nowMono, targetReached)
      obs.pending = reconciled.pending
      obs.pendingUntilMs = reconciled.untilMs
      deepCopy(rachaGardenShared, obs)

proc publishSteamVrObservation*(running: bool, error = "") {.gcsafe.} =
  ## Replace the shared SteamVR observation while reconciling any pending transition.
  let
    nowMono = controlClockMs()
    nowWall = wallMs()
  var obs = SteamVrObservation(
    observed: true,
    running: running,
    error: error,
    observedMs: nowMono,
    updatedMs: nowWall
  )
  {.cast(gcsafe).}:
    withLock controlsLock:
      let targetReached =
        case steamVrShared.pending
        of ptNone: true
        of ptStarting: running or error.len > 0
        of ptStopping: (not running) or error.len > 0
      let reconciled = reconcilePending(
        steamVrShared.pending, steamVrShared.pendingUntilMs, nowMono, targetReached)
      obs.pending = reconciled.pending
      obs.pendingUntilMs = reconciled.untilMs
      deepCopy(steamVrShared, obs)

proc publishFfxivMcpObservation*(running: bool, error = "") {.gcsafe.} =
  ## Replace the shared FFXIV MCP service observation while reconciling any pending transition.
  let
    nowMono = controlClockMs()
    nowWall = wallMs()
  var obs = FfxivMcpObservation(
    observed: true,
    running: running,
    error: error,
    observedMs: nowMono,
    updatedMs: nowWall
  )
  {.cast(gcsafe).}:
    withLock controlsLock:
      let targetReached =
        case ffxivMcpShared.pending
        of ptNone: true
        of ptStarting: running or error.len > 0
        of ptStopping: (not running) or error.len > 0
      let reconciled = reconcilePending(
        ffxivMcpShared.pending, ffxivMcpShared.pendingUntilMs, nowMono, targetReached)
      obs.pending = reconciled.pending
      obs.pendingUntilMs = reconciled.untilMs
      deepCopy(ffxivMcpShared, obs)

proc isFreshControl(observedMs, nowMs: int64): bool =
  ## Accept an observation made within the staleness window of the reader's clock.
  observedMs > 0 and nowMs >= observedMs and nowMs - observedMs <= ControlStaleMs

proc systemMicStatus*(mic: MicObservation, nowMs: int64): JsonNode =
  ## Describe all real microphones as live, muted, mixed, or unavailable.
  var
    state = UnavailableControlState
    reason = ""
  if not mic.observed:
    reason = "Waiting for audio observation"
  elif mic.error.len > 0:
    reason = "Audio unavailable: " & mic.error
  elif not isFreshControl(mic.observedMs, nowMs):
    reason = "Microphone observation is stale"
  elif mic.total == 0:
    reason = "No microphones found"
  elif mic.muted == 0:
    state = LiveState
    reason = "All " & $mic.total & " microphones live"
  elif mic.muted == mic.total:
    state = MutedMicState
    reason = "All " & $mic.total & " microphones muted"
  else:
    state = MixedState
    reason = $mic.muted & " of " & $mic.total & " microphones muted"
  result = %*{"state": state, "reason": reason, "updatedMs": mic.updatedMs}

proc discordStatus*(discord: DiscordObservation, nowMs: int64): JsonNode =
  ## Describe Discord as ready only with fresh, complete mute and deafen observations.
  var
    ready = false
    error = discord.error
  if not discord.published:
    error = "Waiting for Discord worker"
  elif not discord.connected:
    if error.len == 0: error = "Discord control not connected"
  elif not discord.muteKnown or not discord.deafKnown:
    if error.len == 0: error = "Discord did not report mute and deafen state"
  elif not isFreshControl(discord.observedMs, nowMs):
    error = "Discord status is stale"
  else:
    ready = true
    error = ""
  result = %*{"state": if ready: ReadyState else: UnavailableControlState,
    "running": discord.running, "muted": ready and discord.muted,
    "deafened": ready and discord.deafened, "error": error, "updatedMs": discord.updatedMs}

proc hippoTurboStatus*(turbo: HippoTurboObservation, nowMs: int64): JsonNode =
  ## Describe High Steel HippoLeap Turbo as ready, running (starting/draining), off, or unavailable.
  var
    state = UnavailableControlState
    error = turbo.error
    stopping = false
  if not turbo.observed:
    error = "Waiting for HippoLeap status"
  elif turbo.error.len > 0:
    state = UnavailableControlState
  elif not isFreshControl(turbo.observedMs, nowMs):
    error = "HippoLeap status is stale"
  elif turbo.pending != ptNone and nowMs < turbo.pendingUntilMs:
    state = "running"
    stopping = turbo.pending == ptStopping
    error = ""
  elif turbo.ready and not turbo.draining:
    state = ReadyState
    error = ""
  elif turbo.serviceActive or turbo.serviceActivating or turbo.draining:
    state = "running"
    stopping = turbo.draining
    error = ""
  elif turbo.blockedByComfy:
    state = UnavailableControlState
    error = "Blocked while ComfyUI is running on high-steel"
  elif turbo.blockedByVr:
    state = UnavailableControlState
    error = "Blocked while VR is running on high-steel"
  else:
    state = "off"
    error = ""
  result = %*{"state": state, "active": turbo.serviceActive, "ready": turbo.ready,
    "draining": turbo.draining or stopping, "stopping": stopping,
    "blockedByComfy": turbo.blockedByComfy,
    "blockedByVr": turbo.blockedByVr,
    "error": error, "updatedMs": turbo.updatedMs}

proc comfyInstanceStatus*(inst: ComfyInstanceObservation, nowMs: int64): JsonNode =
  ## Describe one ComfyUI instance as ready, running (starting/stopping), off, or unavailable.
  var
    state = UnavailableControlState
    error = inst.error
    stopping = false
  if not inst.observed:
    error = "Waiting for ComfyUI status"
  elif inst.error.len > 0:
    state = UnavailableControlState
  elif inst.pending != ptNone and nowMs < inst.pendingUntilMs:
    state = "running"
    stopping = inst.pending == ptStopping
    error = ""
  elif not isFreshControl(inst.observedMs, nowMs):
    error = "ComfyUI status is stale"
  elif inst.ready:
    state = ReadyState
    error = ""
  elif inst.running:
    state = "running"
    error = ""
  elif inst.blockedByTurbo:
    state = UnavailableControlState
    error = "Blocked while HippoLeap Turbo is active on high-steel"
  elif inst.locked:
    state = UnavailableControlState
    error = "Encrypted gocryptfs input/output folders are locked"
  else:
    state = "off"
    error = ""
  result = %*{"state": state, "running": inst.running, "ready": inst.ready,
    "stopping": stopping,
    "blockedByTurbo": inst.blockedByTurbo, "locked": inst.locked,
    "error": error, "updatedMs": inst.updatedMs}

proc rachaDesktopStatus*(rd: RachaDesktopObservation, nowMs: int64): JsonNode =
  ## Describe Racha Desktop on high-steel as ready (on), running (starting/stopping), off, or unavailable.
  var
    state = UnavailableControlState
    error = rd.error
    stopping = false
  if not rd.observed:
    error = "Waiting for Racha Desktop status"
  elif nowMs - rd.observedMs > ControlStaleMs * 3:
    error = "Racha Desktop status is stale"
  elif rd.error.len > 0:
    discard
  elif rd.pending != ptNone and nowMs < rd.pendingUntilMs:
    state = "running"
    stopping = rd.pending == ptStopping
    error = ""
  elif rd.running:
    state = ReadyState
    error = ""
  else:
    state = "off"
    error = ""
  result = %*{"state": state, "running": rd.running, "stopping": stopping,
    "error": error, "updatedMs": rd.updatedMs}

proc rachaGardenStatus*(rg: RachaGardenObservation, nowMs: int64): JsonNode =
  ## Describe the 3-monitor Japanese garden wallpaper as ready (on), running (starting/stopping), off, or unavailable.
  var
    state = UnavailableControlState
    error = rg.error
    stopping = false
  if not rg.observed:
    error = "Waiting for Racha Garden status"
  elif nowMs - rg.observedMs > ControlStaleMs * 3:
    error = "Racha Garden status is stale"
  elif rg.error.len > 0:
    discard
  elif rg.pending != ptNone and nowMs < rg.pendingUntilMs:
    state = "running"
    stopping = rg.pending == ptStopping
    error = ""
  elif rg.running:
    state = ReadyState
    error = ""
  else:
    state = "off"
    error = ""
  result = %*{"state": state, "running": rg.running, "stopping": stopping,
    "error": error, "updatedMs": rg.updatedMs}

proc steamVrStatus*(sv: SteamVrObservation, nowMs: int64): JsonNode =
  ## Describe SteamVR on high-steel as ready (on), running (starting/stopping), off, or unavailable.
  var
    state = UnavailableControlState
    error = sv.error
    stopping = false
  if not sv.observed:
    error = "Waiting for SteamVR status"
  elif nowMs - sv.observedMs > ControlStaleMs * 3:
    error = "SteamVR status is stale"
  elif sv.error.len > 0:
    discard
  elif sv.pending != ptNone and nowMs < sv.pendingUntilMs:
    state = "running"
    stopping = sv.pending == ptStopping
    error = ""
  elif sv.running:
    state = ReadyState
    error = ""
  else:
    state = "off"
    error = ""
  result = %*{"state": state, "running": sv.running, "stopping": stopping,
    "error": error, "updatedMs": sv.updatedMs}

proc ffxivMcpStatus*(fm: FfxivMcpObservation, nowMs: int64): JsonNode =
  ## Describe ffxiv-mcp.service as ready (on), running (starting/stopping), off, or unavailable.
  var
    state = UnavailableControlState
    error = fm.error
    stopping = false
  if not fm.observed:
    error = "Waiting for FFXIV MCP status"
  elif nowMs - fm.observedMs > ControlStaleMs * 3:
    error = "FFXIV MCP status is stale"
  elif fm.error.len > 0:
    discard
  elif fm.pending != ptNone and nowMs < fm.pendingUntilMs:
    state = "running"
    stopping = fm.pending == ptStopping
    error = ""
  elif fm.running:
    state = ReadyState
    error = ""
  else:
    state = "off"
    error = ""
  result = %*{"state": state, "running": fm.running, "stopping": stopping,
    "error": error, "updatedMs": fm.updatedMs}

proc controlStatusJson*(mic: MicObservation, discord: DiscordObservation, nowMs: int64,
    turbo = HippoTurboObservation(), comfy = ComfyObservation(),
    rachaDesktop = RachaDesktopObservation(),
    rachaGarden = RachaGardenObservation(),
    steamVr = SteamVrObservation(),
    ffxivMcp = FfxivMcpObservation()): JsonNode =
  ## Combine control observations into the shared status contract.
  %*{"systemMic": systemMicStatus(mic, nowMs), "discord": discordStatus(discord, nowMs),
    "hippoTurbo": hippoTurboStatus(turbo, nowMs),
    "comfyRachaHighSteel": comfyInstanceStatus(comfy.rachaHighSteel, nowMs),
    "comfyRachaAzem": comfyInstanceStatus(comfy.rachaAzem, nowMs),
    "comfyMonofuelHighSteel": comfyInstanceStatus(comfy.monofuelHighSteel, nowMs),
    "comfyMonofuelAzem": comfyInstanceStatus(comfy.monofuelAzem, nowMs),
    "rachaDesktop": rachaDesktopStatus(rachaDesktop, nowMs),
    "rachaGarden": rachaGardenStatus(rachaGarden, nowMs),
    "steamVr": steamVrStatus(steamVr, nowMs),
    "ffxivMcp": ffxivMcpStatus(ffxivMcp, nowMs)}

proc unavailableControlStatus*(): JsonNode =
  ## Return the status reported before any control has been observed.
  controlStatusJson(MicObservation(), DiscordObservation(), 0)

proc readControlStatus*(): JsonNode {.gcsafe.} =
  ## Return an owned copy of all observed control statuses.
  var
    mic: MicObservation
    discord: DiscordObservation
    turbo: HippoTurboObservation
    comfy: ComfyObservation
    rachaDesktop: RachaDesktopObservation
    rachaGarden: RachaGardenObservation
    steamVr: SteamVrObservation
    ffxivMcp: FfxivMcpObservation
  {.cast(gcsafe).}:
    withLock controlsLock:
      deepCopy(mic, micShared)
      deepCopy(discord, discordShared)
      deepCopy(turbo, hippoTurboShared)
      deepCopy(comfy, comfyShared)
      deepCopy(rachaDesktop, rachaDesktopShared)
      deepCopy(rachaGarden, rachaGardenShared)
      deepCopy(steamVr, steamVrShared)
      deepCopy(ffxivMcp, ffxivMcpShared)
  result = controlStatusJson(mic, discord, controlClockMs(), turbo, comfy, rachaDesktop,
    rachaGarden, steamVr, ffxivMcp)
  result["calls"] = readDiscordCallStatus()
  result["hippoCieldalaes"] = cieldalaesStatus()
  result["switchyardFastAbsorb"] = fastAbsorbStatus()
  result["afterDark"] = afterDarkStatus()

proc readIndicators*(): JsonNode {.gcsafe.} =
  ## Return the OBS and control status that selects Deck state artwork.
  %*{"obs": readObsStatus(), "controls": readControlStatus()}

proc isControlAction*(kind: string): bool =
  ## Report whether an action kind has observed control status and state artwork.
  kind in ControlActionKinds

proc flag(node: JsonNode, field: string): bool =
  ## Read a boolean field, treating anything else as false.
  let value = node{field}
  not value.isNil and value.kind == JBool and value.getBool()

proc discordReady(controls: JsonNode): bool =
  ## Report whether the Discord status is fresh and complete.
  controls{"discord"}{"state"}.getStr() == ReadyState

proc controlVisualState*(action: string, controls: JsonNode): string =
  ## Choose the visual state for a control action, or "" for its base visual.
  ## Missing or malformed status is unavailable, never an OFF state.
  let discord = controls{"discord"}
  result = BaseVisual
  case action
  of "microphones":
    case controls{"systemMic"}{"state"}.getStr()
    of LiveState: result = BaseVisual
    of MutedMicState: result = MutedVisual
    of MixedState: result = MixedVisual
    else: result = UnavailableVisual
  of "discord":
    if not controls.discordReady(): result = UnavailableVisual
    elif discord.flag("deafened"): result = DeafenedVisual
    elif discord.flag("muted"): result = MutedVisual
  of "discordDeafen":
    if not controls.discordReady(): result = UnavailableVisual
    elif discord.flag("deafened"): result = DeafenedVisual
  of "openDiscord":
    if controls.discordReady(): result = ReadyVisual
    elif discord.flag("running"): result = RunningVisual
  of "discordAcceptVoice", "discordAcceptVideo":
    let calls = controls{"calls"}
    if calls{"state"}.getStr() notin ["idle", "ringing"]: result = UnavailableVisual
    elif calls{"state"}.getStr() == "ringing" and
        calls.flag(if action == "discordAcceptVideo": "videoAvailable" else: "voiceAvailable"):
      result = ReadyVisual
  of "switchyardFastAbsorb":
    case controls{"switchyardFastAbsorb"}{"state"}.getStr()
    of ReadyState: result = ReadyVisual
    of "paused": result = PausedVisual
    of "running": result = RunningVisual
    of "off": result = BaseVisual
    else: result = UnavailableVisual
  of "hippoCieldalaes", "hippoTurbo", "afterDark", "comfyRachaHighSteel", "comfyRachaAzem", "comfyMonofuelHighSteel", "comfyMonofuelAzem":
    case controls{action}{"state"}.getStr()
    of ReadyState: result = ReadyVisual
    of "running": result = RunningVisual
    of "off": result = BaseVisual
    else: result = UnavailableVisual
  of "rachaDesktop":
    case controls{"rachaDesktop"}{"state"}.getStr()
    of ReadyState: result = ReadyVisual
    of "running": result = RunningVisual
    of "off": result = BaseVisual
    else: result = UnavailableVisual
  of "rachaGarden":
    case controls{"rachaGarden"}{"state"}.getStr()
    of ReadyState: result = ReadyVisual
    of "running": result = RunningVisual
    of "off": result = BaseVisual
    else: result = UnavailableVisual
  of "steamVr":
    case controls{"steamVr"}{"state"}.getStr()
    of ReadyState: result = ReadyVisual
    of "running": result = RunningVisual
    of "off": result = BaseVisual
    else: result = UnavailableVisual
  of "ffxivMcp":
    case controls{"ffxivMcp"}{"state"}.getStr()
    of ReadyState: result = ReadyVisual
    of "running": result = RunningVisual
    of "off": result = BaseVisual
    else: result = UnavailableVisual
  else:
    discard

proc controlStatusDescription*(action: string, controls: JsonNode): string =
  ## Explain a control action's observed state or missing prerequisite.
  let
    discord = controls{"discord"}
    discordError = discord{"error"}.getStr("Discord status unavailable")
  case action
  of "microphones":
    let mic = controls{"systemMic"}
    result = mic{"reason"}.getStr("Microphone status unavailable")
  of "discord":
    if not controls.discordReady(): result = "Discord control unavailable: " & discordError
    elif discord.flag("deafened"): result = "Discord deafened; press to undeafen and unmute"
    elif discord.flag("muted"): result = "Discord muted"
    else: result = "Discord microphone live"
  of "discordDeafen":
    if not controls.discordReady(): result = "Discord control unavailable: " & discordError
    elif discord.flag("deafened"): result = "Discord deafened"
    else: result = "Discord hearing audio"
  of "openDiscord":
    if controls.discordReady(): result = "Discord open and connected"
    elif discord.flag("running"): result = "Discord open; control connection unavailable"
    else: result = "Discord closed; press to open"
  of "discordAcceptVoice", "discordAcceptVideo":
    let calls = controls{"calls"}
    if calls{"state"}.getStr() notin ["idle", "ringing"]:
      result = "Discord call controls unavailable: " & calls{"error"}.getStr("Waiting for desktop controls")
    elif calls{"state"}.getStr() == "ringing" and
        calls.flag(if action == "discordAcceptVideo": "videoAvailable" else: "voiceAvailable"):
      result = if action == "discordAcceptVideo": "Incoming call; answer with video" else: "Incoming call; answer with voice"
    else: result = "Waiting for an incoming call with this answer option"
  of "hippoCieldalaes":
    let ciel = controls{action}
    case ciel{"state"}.getStr()
    of "ready": result = "Cieldalaes ready. Press to drain and stop."
    of "running": result = "Cieldalaes starting or draining."
    of "off": result = "Cieldalaes off. Press to start on AC power."
    of "unavailable":
      case ciel{"observation"}.getStr()
      of "comfyRunning": result = "Cieldalaes blocked by ComfyUI."
      of "battery": result = "Cieldalaes blocked on battery power."
      of "hippoBusy": result = "Cieldalaes busy: another hippo_leap process is running."
      of "lowMemory": result = "Cieldalaes blocked: less than 32 GiB RAM available."
      else: result = "Cieldalaes unavailable."
    else: result = "Cieldalaes unavailable (" & ciel{"observation"}.getStr("unknown") & ")."
  of "switchyardFastAbsorb":
    let absorb = controls{action}
    case absorb{"state"}.getStr()
    of "ready":
      result = "Switchyard fast-absorb ON (active; " &
        $absorb{"inFlight"}.getInt(0) & "/" & $absorb{"maxInFlight"}.getInt(0) &
        " in-flight, " & $absorb{"pinnedSessions"}.getInt(0) & " pinned). Press to disable."
    of "paused":
      result = "Switchyard fast-absorb ON (waiting: high-steel " &
        absorb{"fastState"}.getStr("unavailable") & "). Press to disable."
    of "running": result = "Switchyard fast-absorb updating."
    of "off":
      result = "Switchyard fast-absorb OFF (high-steel " &
        absorb{"fastState"}.getStr("unknown") & "). Press to enable."
    else:
      let err = absorb{"error"}.getStr()
      result = if err.len > 0: "Switchyard fast-absorb unavailable: " & err
        else: "Switchyard fast-absorb unavailable."
  of "afterDark":
    let ad = controls{action}
    case ad{"state"}.getStr()
    of "ready": result = "Azem After Dark (:1237) ON. Press to stop."
    of "running": result = "Azem After Dark (:1237) starting, loading, or stopping."
    of "off": result = "Azem After Dark (:1237) OFF. Press to start."
    else:
      let err = ad{"error"}.getStr()
      result = if err.len > 0: "Azem After Dark (:1237) unavailable: " & err
        else: "Azem After Dark (:1237) unavailable."
  of "hippoTurbo":
    let turbo = controls{"hippoTurbo"}
    case turbo{"state"}.getStr()
    of ReadyState: result = "High Steel HippoLeap Turbo ON; press to drain and stop for gaming"
    of "running":
      result = if turbo.flag("draining"): "High Steel HippoLeap draining active requests"
               else: "High Steel HippoLeap loading onto 7900 XTX"
    of "off": result = "High Steel HippoLeap Turbo OFF (gaming mode); press to start"
    else:
      if turbo.flag("blockedByComfy"):
        result = "High Steel HippoLeap Turbo blocked: ComfyUI is running on high-steel"
      elif turbo.flag("blockedByVr"):
        result = "High Steel HippoLeap Turbo blocked: VR is running on high-steel"
      else:
        result = "High Steel HippoLeap status unavailable: " & turbo{"error"}.getStr("Waiting for service status")
  of "comfyRachaHighSteel", "comfyRachaAzem", "comfyMonofuelHighSteel", "comfyMonofuelAzem":
    let
      inst = controls{action}
      label = case action
        of "comfyRachaHighSteel": "Racha ComfyUI on High Steel (:8188)"
        of "comfyRachaAzem": "Racha ComfyUI on Azem (:8188)"
        of "comfyMonofuelHighSteel": "Monofuel ComfyUI on High Steel (:8189)"
        else: "Monofuel ComfyUI on Azem (:8189)"
    case inst{"state"}.getStr()
    of ReadyState: result = label & " ON; press to stop"
    of "running":
      result = label & (if inst.flag("stopping"): " stopping" else: " starting")
    of "off": result = label & " OFF; press to start"
    else: result = label & " unavailable: " & inst{"error"}.getStr("Waiting for status")
  of "rachaDesktop":
    let rd = controls{"rachaDesktop"}
    case rd{"state"}.getStr()
    of ReadyState: result = "Racha Desktop ON; press to stop"
    of "running":
      result = if rd.flag("stopping"): "Racha Desktop stopping" else: "Racha Desktop starting"
    of "off": result = "Racha Desktop OFF; press to start"
    else: result = "Racha Desktop status unavailable: " & rd{"error"}.getStr("Waiting for status")
  of "rachaGarden":
    let rg = controls{"rachaGarden"}
    case rg{"state"}.getStr()
    of ReadyState: result = "Racha Garden wallpaper ON; press to stop"
    of "running":
      result = if rg.flag("stopping"): "Racha Garden wallpaper stopping" else: "Racha Garden wallpaper starting"
    of "off": result = "Racha Garden wallpaper OFF; press to start"
    else: result = "Racha Garden status unavailable: " & rg{"error"}.getStr("Waiting for status")
  of "steamVr":
    let sv = controls{"steamVr"}
    case sv{"state"}.getStr()
    of ReadyState: result = "SteamVR ON; press to stop"
    of "running":
      result = if sv.flag("stopping"): "SteamVR stopping" else: "SteamVR starting"
    of "off": result = "SteamVR OFF; press to start"
    else: result = "SteamVR status unavailable: " & sv{"error"}.getStr("Waiting for status")
  of "ffxivMcp":
    let fm = controls{"ffxivMcp"}
    case fm{"state"}.getStr()
    of ReadyState: result = "FFXIV MCP ON; press to stop"
    of "running":
      result = if fm.flag("stopping"): "FFXIV MCP stopping" else: "FFXIV MCP starting"
    of "off": result = "FFXIV MCP OFF; press to start"
    else: result = "FFXIV MCP status unavailable: " & fm{"error"}.getStr("Waiting for status")
  else:
    result = ""

proc actionVisualState*(kind, operation: string, indicators: JsonNode): string =
  ## Choose a key's visual state from an action kind and the combined indicators.
  if kind == ObsKind: obsVisualState(operation, indicators{"obs"})
  elif kind.isControlAction(): controlVisualState(kind, indicators{"controls"})
  else: BaseVisual

proc actionStatusDescription*(kind, operation: string, indicators: JsonNode): string =
  ## Describe a key's observed state from an action kind and the combined indicators.
  if kind == ObsKind: obsStatusDescription(operation, indicators{"obs"})
  elif kind.isControlAction(): controlStatusDescription(kind, indicators{"controls"})
  else: ""

proc manifestStatusAction*(entry: JsonNode): tuple[kind, operation: string] =
  ## Return the status-bearing action a prepared manifest entry names, if any.
  if entry.isNil or entry.kind != JObject: return
  let
    operation = entry{"obsOperation"}
    control = entry{"controlAction"}
  if not operation.isNil and operation.kind == JString:
    result = (ObsKind, operation.getStr())
  elif not control.isNil and control.kind == JString and control.getStr().isControlAction():
    result = (control.getStr(), "")

proc selectKeyVisual*(entry: JsonNode, indicators: JsonNode): JsonNode =
  ## Return the prepared variant of a manifest key entry for the indicators, or
  ## the entry itself when it has no status action or no variant for the state.
  result = entry
  let (kind, operation) = entry.manifestStatusAction()
  if kind.len > 0:
    let
      state = actionVisualState(kind, operation, indicators)
      states = entry{"states"}
    if state.len > 0 and not states.isNil and states.kind == JObject and
        states{state} != nil and states[state].kind == JObject:
      result = states[state]
