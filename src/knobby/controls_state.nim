import
  std/[json, locks, monotimes, times],
  ./[audio_status, discord_calls, obs_state]

type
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
    serviceActive*, serviceActivating*, ready*, draining*, blockedByComfy*: bool
    error*: string
    observedMs*: int64
    updatedMs*: int64
  ComfyInstanceObservation* = object
    ## Observed state of one ComfyUI instance on high-steel or Azem.
    observed*: bool
    running*, ready*, blockedByTurbo*, locked*: bool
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
    error*: string
    observedMs*: int64
    updatedMs*: int64

const
  ControlActionKinds* = ["microphones", "discord", "discordDeafen", "openDiscord",
    "discordAcceptVoice", "discordAcceptVideo", "hippoTurbo",
    "comfyRachaHighSteel", "comfyRachaAzem", "comfyMonofuelHighSteel", "comfyMonofuelAzem",
    "rachaDesktop"]
  ControlStaleMs* = 4000
  LiveState* = "live"
  MutedMicState* = "muted"
  MixedState* = "mixed"
  UnavailableControlState* = "unavailable"
  ReadyState* = "ready"
  DeafenedVisual = "deafened"
  MutedVisual = "muted"
  MixedVisual = "mixed"
  UnavailableVisual = "unavailable"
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

proc publishHippoTurboObservation*(serviceActive, serviceActivating, ready, draining: bool,
    error = "", blockedByComfy = false) {.gcsafe.} =
  ## Replace the shared HippoLeap Turbo observation with the newest service and health check.
  let observation = HippoTurboObservation(
    observed: true,
    serviceActive: serviceActive,
    serviceActivating: serviceActivating,
    ready: ready,
    draining: draining,
    blockedByComfy: blockedByComfy,
    error: error,
    observedMs: controlClockMs(),
    updatedMs: wallMs())
  {.cast(gcsafe).}:
    withLock controlsLock: deepCopy(hippoTurboShared, observation)

proc publishComfyObservation*(observation: ComfyObservation) {.gcsafe.} =
  ## Replace the shared Monolab ComfyUI observation with the newest worker poll.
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
    withLock controlsLock: deepCopy(comfyShared, stamped)

proc publishRachaDesktopObservation*(running: bool, error = "") {.gcsafe.} =
  ## Replace the shared Racha Desktop observation with the newest worker poll.
  let obs = RachaDesktopObservation(
    observed: true,
    running: running,
    error: error,
    observedMs: controlClockMs(),
    updatedMs: wallMs()
  )
  {.cast(gcsafe).}:
    withLock controlsLock: deepCopy(rachaDesktopShared, obs)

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
  if not turbo.observed:
    error = "Waiting for HippoLeap status"
  elif turbo.error.len > 0:
    state = UnavailableControlState
  elif not isFreshControl(turbo.observedMs, nowMs):
    error = "HippoLeap status is stale"
  elif turbo.ready and not turbo.draining:
    state = ReadyState
    error = ""
  elif turbo.serviceActive or turbo.serviceActivating or turbo.draining:
    state = "running"
    error = ""
  elif turbo.blockedByComfy:
    state = UnavailableControlState
    error = "Blocked while ComfyUI is running on high-steel"
  else:
    state = "off"
    error = ""
  result = %*{"state": state, "active": turbo.serviceActive, "ready": turbo.ready,
    "draining": turbo.draining, "blockedByComfy": turbo.blockedByComfy,
    "error": error, "updatedMs": turbo.updatedMs}

proc comfyInstanceStatus*(inst: ComfyInstanceObservation, nowMs: int64): JsonNode =
  ## Describe one ComfyUI instance as ready, running (starting), off, or unavailable.
  var
    state = UnavailableControlState
    error = inst.error
  if not inst.observed:
    error = "Waiting for ComfyUI status"
  elif inst.error.len > 0:
    state = UnavailableControlState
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
    "blockedByTurbo": inst.blockedByTurbo, "locked": inst.locked,
    "error": error, "updatedMs": inst.updatedMs}

proc rachaDesktopStatus*(rd: RachaDesktopObservation, nowMs: int64): JsonNode =
  ## Describe Racha Desktop on high-steel as ready (running), off, or unavailable.
  var
    state = UnavailableControlState
    error = rd.error
  if not rd.observed:
    error = "Waiting for Racha Desktop status"
  elif nowMs - rd.observedMs > ControlStaleMs * 3:
    error = "Racha Desktop status is stale"
  elif rd.error.len > 0:
    discard
  elif rd.running:
    state = ReadyState
    error = ""
  else:
    state = "off"
    error = ""
  result = %*{"state": state, "running": rd.running, "error": error, "updatedMs": rd.updatedMs}

proc controlStatusJson*(mic: MicObservation, discord: DiscordObservation, nowMs: int64,
    turbo = HippoTurboObservation(), comfy = ComfyObservation(),
    rachaDesktop = RachaDesktopObservation()): JsonNode =
  ## Combine control observations into the shared status contract.
  %*{"systemMic": systemMicStatus(mic, nowMs), "discord": discordStatus(discord, nowMs),
    "hippoTurbo": hippoTurboStatus(turbo, nowMs),
    "comfyRachaHighSteel": comfyInstanceStatus(comfy.rachaHighSteel, nowMs),
    "comfyRachaAzem": comfyInstanceStatus(comfy.rachaAzem, nowMs),
    "comfyMonofuelHighSteel": comfyInstanceStatus(comfy.monofuelHighSteel, nowMs),
    "comfyMonofuelAzem": comfyInstanceStatus(comfy.monofuelAzem, nowMs),
    "rachaDesktop": rachaDesktopStatus(rachaDesktop, nowMs)}

proc unavailableControlStatus*(): JsonNode =
  ## Return the status reported before any control has been observed.
  controlStatusJson(MicObservation(), DiscordObservation(), 0)

proc readControlStatus*(): JsonNode {.gcsafe.} =
  ## Return an owned copy of the microphone, Discord, HippoLeap Turbo, ComfyUI, and Racha Desktop status.
  var
    mic: MicObservation
    discord: DiscordObservation
    turbo: HippoTurboObservation
    comfy: ComfyObservation
    rachaDesktop: RachaDesktopObservation
  {.cast(gcsafe).}:
    withLock controlsLock:
      deepCopy(mic, micShared)
      deepCopy(discord, discordShared)
      deepCopy(turbo, hippoTurboShared)
      deepCopy(comfy, comfyShared)
      deepCopy(rachaDesktop, rachaDesktopShared)
  result = controlStatusJson(mic, discord, controlClockMs(), turbo, comfy, rachaDesktop)
  result["calls"] = readDiscordCallStatus()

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
  of "hippoTurbo":
    case controls{"hippoTurbo"}{"state"}.getStr()
    of ReadyState: result = ReadyVisual
    of "running": result = RunningVisual
    of "off": result = BaseVisual
    else: result = UnavailableVisual
  of "comfyRachaHighSteel", "comfyRachaAzem", "comfyMonofuelHighSteel", "comfyMonofuelAzem":
    case controls{action}{"state"}.getStr()
    of ReadyState: result = ReadyVisual
    of "running": result = RunningVisual
    of "off": result = BaseVisual
    else: result = UnavailableVisual
  of "rachaDesktop":
    case controls{"rachaDesktop"}{"state"}.getStr()
    of ReadyState: result = ReadyVisual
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
    of "running": result = label & " starting"
    of "off": result = label & " OFF; press to start"
    else: result = label & " unavailable: " & inst{"error"}.getStr("Waiting for status")
  of "rachaDesktop":
    let rd = controls{"rachaDesktop"}
    case rd{"state"}.getStr()
    of ReadyState: result = "Racha Desktop ON; press to stop"
    of "off": result = "Racha Desktop OFF; press to start"
    else: result = "Racha Desktop status unavailable: " & rd{"error"}.getStr("Waiting for status")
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
