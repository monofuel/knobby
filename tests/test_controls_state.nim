import
  std/[json, strutils, unittest],
  knobby/[audio_status, controls_state, obs_state, status]

type
  ProtocolFourReader = object
    ## The snapshot fields a viewer built before control status decodes.
    version: int
    session: string
    obs: JsonNode

proc mics(states: varargs[bool]): seq[AudioLevel] =
  ## Build microphone observations with the given mute flags.
  for index, muted in states:
    result.add(AudioLevel(name: "Mic " & $index, muted: muted))

proc micState(states: varargs[bool]): string =
  ## Return the systemMic state for a fresh observation.
  systemMicStatus(micObservation(mics(states), 1000), 1000)["state"].getStr()

proc ready(muted, deafened: bool, running = true): JsonNode =
  ## Build a ready control status with the given Discord voice flags.
  let discord = DiscordObservation(published: true, connected: true, running: running,
    muteKnown: true, muted: muted, deafKnown: true, deafened: deafened, observedMs: 1000)
  controlStatusJson(micObservation(mics(false), 1000), discord, 1000)

suite "system microphone status":
  test "all real microphones decide live, muted, or mixed":
    check micState(false, false) == "live"
    check micState(true, true) == "muted"
    check micState(true, false) == "mixed"

  test "no microphones, errors, and stale observations are unavailable":
    check micState() == "unavailable"
    check systemMicStatus(MicObservation(), 1000)["state"].getStr() == "unavailable"
    let failed = MicObservation(observed: true, error: "pactl: timed out", observedMs: 1000)
    check systemMicStatus(failed, 1000)["state"].getStr() == "unavailable"
    check "timed out" in systemMicStatus(failed, 1000)["reason"].getStr()
    let fresh = micObservation(mics(true), 1000)
    check systemMicStatus(fresh, 1000 + ControlStaleMs)["state"].getStr() == "muted"
    check systemMicStatus(fresh, 1001 + ControlStaleMs)["state"].getStr() == "unavailable"

suite "Discord status":
  test "ready requires a connected, complete, fresh observation":
    check ready(true, false)["discord"]["state"].getStr() == "ready"
    var partial = DiscordObservation(published: true, connected: true, muteKnown: true,
      muted: true, observedMs: 1000)
    let missing = discordStatus(partial, 1000)
    check missing["state"].getStr() == "unavailable"
    check not missing["muted"].getBool()
    check discordStatus(DiscordObservation(), 0)["error"].getStr().len > 0

  test "app presence is reported separately from control readiness":
    let closed = discordStatus(DiscordObservation(published: true, running: true,
      error: "Discord RPC connection failed"), 1000)
    check closed["state"].getStr() == "unavailable"
    check closed["running"].getBool()

suite "control visual selection":
  test "microphone keys show muted, mixed, or grey unavailable":
    let unavailable = unavailableControlStatus()
    check controlVisualState("microphones", unavailable) == "unavailable"
    var status = ready(false, false)
    check controlVisualState("microphones", status) == ""
    status["systemMic"]["state"] = %"mixed"
    check controlVisualState("microphones", status) == "mixed"
    status["systemMic"]["state"] = %"muted"
    check controlVisualState("microphones", status) == "muted"

  test "Discord keys never claim a state they did not observe":
    for action in ["discord", "discordDeafen"]:
      check controlVisualState(action, unavailableControlStatus()) == "unavailable"
      check controlVisualState(action, nil) == "unavailable"
      check controlVisualState(action, %*{"discord": {"state": "ready", "muted": "yes"}}) != "muted"
    check controlVisualState("discord", ready(false, false)) == ""
    check controlVisualState("discord", ready(true, false)) == "muted"
    check controlVisualState("discord", ready(true, true)) == "deafened"
    check controlVisualState("discordDeafen", ready(true, false)) == ""
    check controlVisualState("discordDeafen", ready(true, true)) == "deafened"

  test "Open Discord distinguishes closed, running, and connected":
    check controlVisualState("openDiscord", unavailableControlStatus()) == ""
    check controlStatusDescription("openDiscord", unavailableControlStatus()) ==
      "Discord closed; press to open"
    let running = controlStatusJson(MicObservation(),
      DiscordObservation(published: true, running: true), 1000)
    check controlVisualState("openDiscord", running) == "running"
    check controlVisualState("openDiscord", ready(false, false)) == "ready"

  test "Hippo Turbo distinguishes off, loading/draining, ready, and unavailable":
    check "hippoTurbo".isControlAction()
    check controlVisualState("hippoTurbo", unavailableControlStatus()) == "unavailable"
    let offState = controlStatusJson(MicObservation(), DiscordObservation(), 1000,
      HippoTurboObservation(observed: true, observedMs: 1000))
    check controlVisualState("hippoTurbo", offState) == ""
    check "OFF" in controlStatusDescription("hippoTurbo", offState)
    let loadingState = controlStatusJson(MicObservation(), DiscordObservation(), 1000,
      HippoTurboObservation(observed: true, serviceActive: true, observedMs: 1000))
    check controlVisualState("hippoTurbo", loadingState) == "running"
    let readyState = controlStatusJson(MicObservation(), DiscordObservation(), 1000,
      HippoTurboObservation(observed: true, serviceActive: true, ready: true, observedMs: 1000))
    check controlVisualState("hippoTurbo", readyState) == "ready"
    check "ON" in controlStatusDescription("hippoTurbo", readyState)
    let drainingState = controlStatusJson(MicObservation(), DiscordObservation(), 1000,
      HippoTurboObservation(observed: true, serviceActive: true, ready: true, draining: true, observedMs: 1000))
    check controlVisualState("hippoTurbo", drainingState) == "running"
    check "draining" in controlStatusDescription("hippoTurbo", drainingState)
    let blockedTurbo = controlStatusJson(MicObservation(), DiscordObservation(), 1000,
      HippoTurboObservation(observed: true, blockedByComfy: true, observedMs: 1000))
    check controlVisualState("hippoTurbo", blockedTurbo) == "unavailable"
    check "ComfyUI" in controlStatusDescription("hippoTurbo", blockedTurbo)
    let vrBlockedTurbo = controlStatusJson(MicObservation(), DiscordObservation(), 1000,
      HippoTurboObservation(observed: true, blockedByVr: true, observedMs: 1000))
    check controlVisualState("hippoTurbo", vrBlockedTurbo) == "unavailable"
    check "VR" in controlStatusDescription("hippoTurbo", vrBlockedTurbo)
    check shouldAutoStopHippoTurboForVr(true, true, false, false, false)
    check shouldAutoStopHippoTurboForVr(true, false, true, false, false)
    check not shouldAutoStopHippoTurboForVr(false, true, false, false, false)
    check not shouldAutoStopHippoTurboForVr(true, false, false, false, false)
    check not shouldAutoStopHippoTurboForVr(true, true, false, true, false)
    check not shouldAutoStopHippoTurboForVr(true, true, false, false, true)

  test "ComfyUI Monolab controls distinguish off, starting, ready, blocked, locked, and unreachable":
    for kind in ["comfyRachaHighSteel", "comfyRachaAzem", "comfyMonofuelHighSteel", "comfyMonofuelAzem"]:
      check kind.isControlAction()
      check controlVisualState(kind, unavailableControlStatus()) == "unavailable"
    let comfy = ComfyObservation(
      rachaHighSteel: ComfyInstanceObservation(observed: true, running: true, ready: true, observedMs: 1000),
      rachaAzem: ComfyInstanceObservation(observed: true, running: true, ready: false, observedMs: 1000),
      monofuelHighSteel: ComfyInstanceObservation(observed: true, blockedByTurbo: true, observedMs: 1000),
      monofuelAzem: ComfyInstanceObservation(observed: true, locked: true, observedMs: 1000))
    let status = controlStatusJson(MicObservation(), DiscordObservation(), 1000,
      HippoTurboObservation(observed: true, observedMs: 1000), comfy)
    check controlVisualState("comfyRachaHighSteel", status) == "ready"
    check "ON" in controlStatusDescription("comfyRachaHighSteel", status)
    check controlVisualState("comfyRachaAzem", status) == "running"
    check "starting" in controlStatusDescription("comfyRachaAzem", status)
    check controlVisualState("comfyMonofuelHighSteel", status) == "unavailable"
    check "Turbo" in controlStatusDescription("comfyMonofuelHighSteel", status)
    check controlVisualState("comfyMonofuelAzem", status) == "unavailable"
    check "gocryptfs" in controlStatusDescription("comfyMonofuelAzem", status)
    let allOff = controlStatusJson(MicObservation(), DiscordObservation(), 1000,
      HippoTurboObservation(observed: true, observedMs: 1000),
      ComfyObservation(
        rachaHighSteel: ComfyInstanceObservation(observed: true, observedMs: 1000),
        rachaAzem: ComfyInstanceObservation(observed: true, observedMs: 1000),
        monofuelHighSteel: ComfyInstanceObservation(observed: true, observedMs: 1000),
        monofuelAzem: ComfyInstanceObservation(observed: true, observedMs: 1000)))
    for kind in ["comfyRachaHighSteel", "comfyRachaAzem", "comfyMonofuelHighSteel", "comfyMonofuelAzem"]:
      check controlVisualState(kind, allOff) == ""
      check "OFF" in controlStatusDescription(kind, allOff)

  test "toggle controls enter pending running state immediately on start and stop until observed or expired":
    let comfyPending = ComfyObservation(
      rachaHighSteel: ComfyInstanceObservation(
        observed: true, running: false, ready: false,
        pending: ptStarting, pendingUntilMs: 5000, observedMs: 1000),
      rachaAzem: ComfyInstanceObservation(
        observed: true, running: true, ready: true,
        pending: ptStopping, pendingUntilMs: 5000, observedMs: 1000),
      monofuelHighSteel: ComfyInstanceObservation(
        observed: true, running: true, ready: true,
        pending: ptStopping, pendingUntilMs: 5000, observedMs: 1000),
      monofuelAzem: ComfyInstanceObservation(
        observed: true, running: false, ready: false,
        pending: ptStarting, pendingUntilMs: 5000, observedMs: 1000))
    let activeStatus = controlStatusJson(MicObservation(), DiscordObservation(), 2000,
      HippoTurboObservation(observed: true, serviceActive: true, ready: true,
        pending: ptStopping, pendingUntilMs: 5000, observedMs: 1000),
      comfyPending,
      RachaDesktopObservation(observed: true, running: false,
        pending: ptStarting, pendingUntilMs: 5000, observedMs: 1000))
    check controlVisualState("comfyRachaHighSteel", activeStatus) == "running"
    check "starting" in controlStatusDescription("comfyRachaHighSteel", activeStatus)
    check controlVisualState("comfyRachaAzem", activeStatus) == "running"
    check "stopping" in controlStatusDescription("comfyRachaAzem", activeStatus)
    check controlVisualState("comfyMonofuelHighSteel", activeStatus) == "running"
    check "stopping" in controlStatusDescription("comfyMonofuelHighSteel", activeStatus)
    check controlVisualState("comfyMonofuelAzem", activeStatus) == "running"
    check "starting" in controlStatusDescription("comfyMonofuelAzem", activeStatus)
    check controlVisualState("hippoTurbo", activeStatus) == "running"
    check "draining" in controlStatusDescription("hippoTurbo", activeStatus)
    check controlVisualState("rachaDesktop", activeStatus) == "running"
    check "starting" in controlStatusDescription("rachaDesktop", activeStatus)

    let expiredStatus = controlStatusJson(MicObservation(), DiscordObservation(), 5000,
      HippoTurboObservation(observed: true, serviceActive: true, ready: true,
        pending: ptStopping, pendingUntilMs: 5000, observedMs: 4500),
      ComfyObservation(
        rachaHighSteel: ComfyInstanceObservation(
          observed: true, running: false, ready: false,
          pending: ptStarting, pendingUntilMs: 5000, observedMs: 4500),
        rachaAzem: ComfyInstanceObservation(
          observed: true, running: true, ready: true,
          pending: ptStopping, pendingUntilMs: 5000, observedMs: 4500),
        monofuelHighSteel: ComfyInstanceObservation(observed: true, observedMs: 4500),
        monofuelAzem: ComfyInstanceObservation(observed: true, observedMs: 4500)),
      RachaDesktopObservation(observed: true, running: false,
        pending: ptStarting, pendingUntilMs: 5000, observedMs: 4500))
    check controlVisualState("comfyRachaHighSteel", expiredStatus) == ""
    check controlVisualState("comfyRachaAzem", expiredStatus) == "ready"
    check controlVisualState("hippoTurbo", expiredStatus) == "ready"
    check controlVisualState("rachaDesktop", expiredStatus) == ""

    check reconcilePending(ptStopping, 5000, 2000, false) == (ptStopping, 5000'i64)
    check reconcilePending(ptStopping, 5000, 2000, true) == (ptNone, 0'i64)
    check reconcilePending(ptStarting, 5000, 5000, false) == (ptNone, 0'i64)

  test "a press after returning to a sleeping ComfyUI page shows pending immediately":
    let now = ControlStaleMs.int64 + 100
    let instance = ComfyInstanceObservation(observed: true, observedMs: 1,
      pending: ptStarting, pendingUntilMs: now + 1000)
    check comfyInstanceStatus(instance, now)["state"].getStr() == "running"
    check comfyInstanceStatus(instance, now + 1000)["state"].getStr() != "running"

  test "shared publish reconciles ComfyUI and Racha Desktop pending transitions":
    publishComfyObservation(ComfyObservation(
      rachaHighSteel: ComfyInstanceObservation(observed: true, running: true, ready: true),
      rachaAzem: ComfyInstanceObservation(observed: true),
      monofuelHighSteel: ComfyInstanceObservation(observed: true, running: true, ready: true),
      monofuelAzem: ComfyInstanceObservation(observed: true)))
    markComfyPending("comfyMonofuelHighSteel", ptStopping)
    check controlVisualState("comfyMonofuelHighSteel", readControlStatus()) == "running"
    # While the container is still shutting down, polling preserves pending yellow.
    publishComfyObservation(ComfyObservation(
      rachaHighSteel: ComfyInstanceObservation(observed: true, running: true, ready: true),
      rachaAzem: ComfyInstanceObservation(observed: true),
      monofuelHighSteel: ComfyInstanceObservation(observed: true, running: true, ready: true),
      monofuelAzem: ComfyInstanceObservation(observed: true)))
    check controlVisualState("comfyMonofuelHighSteel", readControlStatus()) == "running"
    # Once polling observes the container stopped, pending clears to OFF.
    publishComfyObservation(ComfyObservation(
      rachaHighSteel: ComfyInstanceObservation(observed: true, running: true, ready: true),
      rachaAzem: ComfyInstanceObservation(observed: true),
      monofuelHighSteel: ComfyInstanceObservation(observed: true, running: false, ready: false),
      monofuelAzem: ComfyInstanceObservation(observed: true)))
    check controlVisualState("comfyMonofuelHighSteel", readControlStatus()) == ""

    publishRachaDesktopObservation(running = false)
    markRachaDesktopPending(ptStarting)
    check controlVisualState("rachaDesktop", readControlStatus()) == "running"
    publishRachaDesktopObservation(running = false)
    check controlVisualState("rachaDesktop", readControlStatus()) == "running"
    publishRachaDesktopObservation(running = true)
    check controlVisualState("rachaDesktop", readControlStatus()) == "ready"
    markRachaDesktopPending(ptStopping)
    check controlVisualState("rachaDesktop", readControlStatus()) == "running"
    publishRachaDesktopObservation(running = false)
    check controlVisualState("rachaDesktop", readControlStatus()) == ""

    publishRachaGardenObservation(running = false)
    markRachaGardenPending(ptStarting)
    check controlVisualState("rachaGarden", readControlStatus()) == "running"
    publishRachaGardenObservation(running = false)
    check controlVisualState("rachaGarden", readControlStatus()) == "running"
    publishRachaGardenObservation(running = true)
    check controlVisualState("rachaGarden", readControlStatus()) == "ready"
    markRachaGardenPending(ptStopping)
    check controlVisualState("rachaGarden", readControlStatus()) == "running"
    publishRachaGardenObservation(running = false)
    check controlVisualState("rachaGarden", readControlStatus()) == ""

    publishSteamVrObservation(running = false)
    check controlVisualState("steamVr", readControlStatus()) == ""
    check controlStatusDescription("steamVr", readControlStatus()) == "SteamVR OFF; press to start"
    markSteamVrPending(ptStarting)
    check controlVisualState("steamVr", readControlStatus()) == "running"
    check controlStatusDescription("steamVr", readControlStatus()) == "SteamVR starting"
    publishSteamVrObservation(running = false)
    check controlVisualState("steamVr", readControlStatus()) == "running"
    publishSteamVrObservation(running = true)
    check controlVisualState("steamVr", readControlStatus()) == "ready"
    check controlStatusDescription("steamVr", readControlStatus()) == "SteamVR ON; press to stop"
    markSteamVrPending(ptStopping)
    check controlVisualState("steamVr", readControlStatus()) == "running"
    check controlStatusDescription("steamVr", readControlStatus()) == "SteamVR stopping"
    publishSteamVrObservation(running = true)
    check controlVisualState("steamVr", readControlStatus()) == "running"
    publishSteamVrObservation(running = false)
    check controlVisualState("steamVr", readControlStatus()) == ""

  test "descriptions explain the observed state":
    check controlStatusDescription("discord", ready(true, true)).startsWith("Discord deafened")
    check controlStatusDescription("discord", ready(true, false)) == "Discord muted"
    check "unavailable" in controlStatusDescription("discordDeafen", unavailableControlStatus())
    check controlStatusDescription("microphones", ready(false, false)) == "All 1 microphones live"

  test "answer visuals distinguish idle, actual incoming modes, and unavailable controls":
    for action in ["discordAcceptVoice", "discordAcceptVideo"]:
      check action.isControlAction()
      check controlVisualState(action, %*{}) == "unavailable"
      check controlVisualState(action, %*{"calls": {"state": "idle"}}) == ""
      check controlVisualState(action, %*{"calls": {"state": "idle",
        "voiceAvailable": true, "videoAvailable": true}}) == ""
      check controlVisualState(action, %*{"calls": {"state": "unavailable",
        "voiceAvailable": true, "videoAvailable": true}}) == "unavailable"
      check "Waiting" in controlStatusDescription(action, %*{"calls": {"state": "idle"}})
    let incoming = %*{"calls": {"state": "ringing", "voiceAvailable": true, "videoAvailable": false}}
    check controlVisualState("discordAcceptVoice", incoming) == "ready"
    check controlVisualState("discordAcceptVideo", incoming) == ""
    incoming["calls"]["videoAvailable"] = %true
    check controlVisualState("discordAcceptVideo", incoming) == "ready"
    let key = %*{"normal": [], "controlAction": "discordAcceptVoice",
      "states": {"ready": {"normal": [{"path": "answer.jpg"}]}}}
    check selectKeyVisual(key, %*{"controls": incoming}) == key["states"]["ready"]

  test "manifest entries select control and OBS variants through one function":
    let
      indicators = %*{"obs": {"connected": true, "workspaceReady": true, "minecraftReady": true,
        "recording": true}, "controls": ready(true, true)}
      discordKey = %*{"normal": [], "controlAction": "discord",
        "states": {"deafened": {"normal": [{"path": "d"}]}, "muted": {"normal": []}}}
      obsKey = %*{"normal": [], "obsOperation": "recordToggle",
        "states": {"recording": {"normal": [{"path": "r"}]}}}
      plain = %*{"normal": []}
      unknown = %*{"normal": [], "controlAction": "grok", "states": {"muted": {"normal": []}}}
    check selectKeyVisual(discordKey, indicators) == discordKey["states"]["deafened"]
    check selectKeyVisual(obsKey, indicators) == obsKey["states"]["recording"]
    check selectKeyVisual(plain, indicators) == plain
    check selectKeyVisual(unknown, indicators) == unknown
    check selectKeyVisual(nil, indicators).isNil
    check actionVisualState("obs", "recordToggle", indicators) ==
      obsVisualState("recordToggle", indicators["obs"])
    check actionVisualState("grok", "", indicators) == ""

suite "status snapshot compatibility":
  test "snapshots carry control status additively":
    let encoded = encodeState(StatusSnapshot(version: StatusVersion, session: "s",
      catalog: %*{"buttons": [], "faders": []}))
    check encoded["controls"]["discord"]["state"].getStr() == "unavailable"
    check encoded["version"].getInt() == StatusVersion
    let reader = encoded.to(ProtocolFourReader)
    check reader.session == "s"

  test "snapshots from daemons without control status still decode":
    var node = parseJson(encodeSnapshot(emptyMixer(), "old", 1))
    node.delete("controls")
    let decoded = decodeSnapshot($node)
    check decoded.controls["systemMic"]["state"].getStr() == "unavailable"
