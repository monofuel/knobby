import
  std/[atomics, json, locks, os, strutils],
  ./[actions, after_dark, audio_status, bindings, button_config, button_media, button_runtime,
    cieldalaes, common, controls_state, discord_calls, discord_worker, fader_cache, ipc, midi_events, obs_state, obs_worker,
    razer_lighting, runtime, status, stream_deck, switchyard_absorb, uinput_keys]

from ./stream_deck_player import runConfiguredSession

type
  PendingActions* = object
    buttons*: seq[MidiEvent]
    faders*: array[4, int]
  DeckDriver* = object
    discover*: proc (): string
    open*: proc (path: string): StreamDeck
    log*: proc (message: string)
    retryMs*: int

const
  MaxPendingButtons* = 256
  WorkerPollMs = 10
  StateIntervalMs = 50
  HeartbeatMs = 1000
  RetryMs = 1000
  CachePollMs = 100
  AudioRefreshMs = 2500

var
  actionLock: Lock
  pending: PendingActions
  actionThread, faderThread, deckThread, audioThread, cielThread, fastAbsorbThread, afterDarkThread, turboThread, comfyThread, stateThread: Thread[void]
  persistenceThread: Thread[FaderPositions]
  persistenceStopping: Atomic[bool]
  viewerListening: Atomic[bool]

initLock(actionLock)

proc emptyActions*(): PendingActions =
  ## Create a bounded pending queue with no physical fader updates.
  result.faders = [-1, -1, -1, -1]

proc enqueue*(queue: var PendingActions, events: openArray[MidiEvent]) =
  ## Preserve button order while retaining only the newest pending fader positions.
  for event in events:
    if event.kind == NoteOn:
      if queue.buttons.len >= MaxPendingButtons:
        raise newException(IOError, "Button action queue is full.")
      queue.buttons.add(event)
    elif event.kind == ControlChange and event.controller in 16..19:
      queue.faders[event.controller - 16] = event.value

proc drain*(queue: var PendingActions): seq[MidiEvent] =
  ## Transfer ordered presses and final fader values to the action worker.
  result = move(queue.buttons)
  for index, value in queue.faders:
    if value >= 0:
      result.add(MidiEvent(kind: ControlChange, controller: index + 16, value: value))
  queue = emptyActions()

proc queueActions*(events: openArray[MidiEvent]) =
  ## Resolve button presses immediately and coalesce faders independently of slow actions.
  var faders: seq[MidiEvent]
  for event in events:
    case event.kind
    of NoteOn, NoteOff:
      try:
        routeMixerButton(event.note, event.kind == NoteOn and event.velocity > 0)
      except IOError as error:
        setComponentError("actions", error.msg)
        stderr.writeLine(error.msg)
    of ControlChange: faders.add(event)
    of OtherEvent: discard
  {.cast(gcsafe).}:
    withLock actionLock: pending.enqueue(faders)

proc runActions() {.thread.} =
  ## Dispatch button actions independently of physical faders and Discord RPC I/O.
  while not shouldStop():
    for captured in takeButtonActions():
      try:
        {.cast(gcsafe).}: executeButtonAction(captured["action"])
        setComponentError("actions", "")
      except CatchableError as error:
        setComponentError("actions", error.msg)
        stderr.writeLine("Button action failed: " & error.msg)
    sleep(WorkerPollMs)

proc runFaders() {.thread.} =
  ## Own coalesced fader dispatch so app launchers and desktop helpers cannot stall volume changes.
  let dispatcher = newDispatcher()
  while not shouldStop():
    var events: seq[MidiEvent]
    {.cast(gcsafe).}:
      withLock actionLock: events = pending.drain()
    if events.len > 0:
      try:
        {.cast(gcsafe).}: dispatcher.handleBatch(events)
        setComponentError("actions", "")
      except CatchableError as error:
        setComponentError("actions", error.msg)
        stderr.writeLine("Action execution failed: " & error.msg)
    sleep(WorkerPollMs)

proc superviseDeck*(driver: DeckDriver, shouldStop: proc (): bool) =
  ## Own Stream Deck images and input, rediscovering the device by identity
  ## after absence, open failures, and session errors.
  var lastError = ""
  while not shouldStop():
    try:
      let path = driver.discover()
      if path.len == 0:
        setDeckConnection(false, "Disconnected")
        resetDeckInput()
      else:
        var connected = false
        runConfiguredSession(driver.open(path), shouldStop,
          proc (event: StreamDeckKeyEvent) =
            ## Observe all edges while routing only eligible fresh presses.
            observeDeck(event)
            try: routeDeckButton(event.keyIndex, event.pressed)
            except IOError as error:
              setComponentError("actions", error.msg)
              driver.log(error.msg),
          readDeckPage,
          proc () =
            ## Announce a ready page only after all fifteen images are uploaded.
            deckPageReady()
            setDeckConnection(true)
            if not connected:
              connected = true
              lastError.setLen(0)
              driver.log("Stream Deck connected at " & path & "."))
        resetDeckInput()
        lastError.setLen(0)
    except CatchableError as error:
      setDeckConnection(false, error.msg)
      resetDeckInput()
      if error.msg != lastError:
        driver.log("Stream Deck unavailable: " & error.msg)
        lastError = error.msg
    for _ in 0..<driver.retryMs div WorkerPollMs:
      if shouldStop(): break
      sleep(WorkerPollMs)

proc writeDeckLog(message: string) =
  ## Write a Stream Deck lifecycle message to the service log.
  stderr.writeLine(message)

proc runDeck() {.thread.} =
  ## Supervise the physical Stream Deck without depending on GUI availability.
  {.cast(gcsafe).}:
    superviseDeck(DeckDriver(
      discover: proc (): string =
        ## Find the MK.2 through the system hidraw class.
        discoverStreamDeck(),
      open: openStreamDeck, log: writeDeckLog, retryMs: RetryMs), shouldStop)

proc runAudio() {.thread.} =
  ## Publish actual audio and USB presence independently of input and UI loops.
  while not shouldStop():
    try:
      let audio = parseAudioStatus(runAudioCommand("pactl", @["--format=json", "list"]),
        runAudioCommand("pactl", @["get-default-sink"]))
      var targets: array[3, seq[AudioLevel]]
      for stream in audio.streams:
        let steam = isSteamGame(stream.processId)
        for index in 0..2:
          if stream.matchesFader(index + 17, steam): targets[index].add(stream)
      setAudioState(audio, targets)
      observeMicrophones(audio.microphones)
    except CatchableError as error:
      setComponentError("audio", error.msg)
      observeMicrophoneFailure(error.msg)
    var present = false
    try:
      present = observeMousepadAttachment().len > 0
    except IOError:
      present = false
    setMousepadPresence(present)
    for tick in 1..AudioRefreshMs div CachePollMs:
      if shouldStop(): break
      sleep(CachePollMs)
      if tick * CachePollMs >= HeartbeatMs and audioChanged.exchange(false): break

const
  ContainerRefreshMs = 1500
  ComfyActions = {ComfyRachaHighSteelAction, ComfyRachaAzemAction,
    ComfyMonofuelHighSteelAction, ComfyMonofuelAzemAction}
  HippoLeapHealthUrl = "http://127.0.0.1:1235/health"

var
  containerLock: Lock
  nextContainerRead: int64
  cachedContainers: tuple[racha, personal: bool]

initLock(containerLock)

proc localContainers(): tuple[racha, personal: bool] =
  ## Share one Docker listing between status workers. Button presses still check live state.
  withLock containerLock:
    if monotonicMs() >= nextContainerRead:
      let names = runAudioCommand("docker", @["ps", "--format", "{{.Names}}"]).splitLines()
      cachedContainers = (RachaComfyContainer in names, MonofuelComfyContainer in names)
      nextContainerRead = monotonicMs() + ContainerRefreshMs
    result = cachedContainers

proc runHippoTurbo() {.thread.} =
  ## Observe high-steel HippoLeap systemd, /health readiness, and SteamVR process state.
  var vrAutoStopTriggered = false
  while not shouldStop():
    try:
      let steamVrRunning = isSteamVrRunning()
      publishSteamVrObservation(running = steamVrRunning)
      let (mcpOut, mcpCode) = runShellCommand("systemctl --user show -p ActiveState --value " & FfxivMcpServiceName)
      if mcpCode != 0:
        publishFfxivMcpObservation(false, "systemctl unavailable")
      else:
        publishFfxivMcpObservation(running = mcpOut.strip() == "active")
      let (stateOut, stateCode) = runShellCommand("systemctl --user show -p ActiveState --value " & HippoLeapServiceName)
      if stateCode != 0:
        publishHippoTurboObservation(false, false, false, false, "systemctl unavailable")
      else:
        let activeState = stateOut.strip()
        let isActive = activeState == "active"
        let isActivating = activeState in ["activating", "reloading"]
        let isDeactivating = activeState == "deactivating"
        var isReady = false
        var isDraining = isDeactivating
        if not isActive and not isActivating:
          vrAutoStopTriggered = false
        let visible = viewerListening.load() or deckShows({HippoTurboAction})
        let vrRunning = steamVrRunning or ((isActive or isActivating or visible) and isHighSteelVrRunning())
        if shouldAutoStopHippoTurboForVr(vrRunning, isActive, isActivating, isDraining, vrAutoStopTriggered):
          vrAutoStopTriggered = true
          stopHippoTurbo("VR detected on high-steel")
          isDraining = true
        elif isActive or isActivating:
          let (healthOut, healthCode) = runShellCommand("curl -s --max-time 1 " & HippoLeapHealthUrl)
          if healthCode == 0 and healthOut.strip().len > 0:
            try:
              let h = parseJson(healthOut)
              let st = h{"state"}.getStr()
              isReady = h{"status"}.getStr() == "ok" and st == "ready" and h{"loaded"}.getBool(false)
              if st == "draining":
                isDraining = true
            except CatchableError:
              discard
        var blockedByComfy = false
        if visible and not (isActive or isActivating or isDraining):
          let containers = localContainers()
          blockedByComfy = containers.racha or containers.personal
        let blockedByVr = not (isActive or isActivating or isDraining) and vrRunning
        publishHippoTurboObservation(isActive, isActivating, isReady, isDraining,
          blockedByComfy = blockedByComfy, blockedByVr = blockedByVr)
    except CatchableError as error:
      publishHippoTurboObservation(false, false, false, false, error.msg)
    for _ in 0..<RetryMs div WorkerPollMs:
      if shouldStop(): break
      sleep(WorkerPollMs)

const
  ComfyPollMs = 1500

proc isLocalComfyHttpReady(port: int): bool =
  ## Probe local ComfyUI HTTP readiness on the given loopback port.
  let (_, code) = runShellCommand("curl -sf --max-time 1 http://127.0.0.1:" & $port & "/system_stats >/dev/null 2>&1")
  code == 0

proc probeAzemComfyHttp(port: int): ComfyInstanceObservation =
  ## Probe Azem ComfyUI over HTTP without SSH: 0=ready, 7=refused(off), 28=timeout(unreachable).
  let (_, code) = runShellCommand(
    "curl -sf --max-time 1 http://" & AzemComfyHost & ":" & $port & "/system_stats >/dev/null 2>&1")
  if code == 0:
    result = ComfyInstanceObservation(observed: true, running: true, ready: true)
  elif code == 7:
    result = ComfyInstanceObservation(observed: true, running: false, ready: false)
  elif code == 28:
    result = ComfyInstanceObservation(observed: true, error: "Azem unreachable")
  else:
    result = ComfyInstanceObservation(observed: true, running: false, ready: false)

proc runComfy() {.thread.} =
  ## Observe Racha (:8188) and Monofuel (:8189) ComfyUI instances.
  while not shouldStop():
    try:
      if not viewerListening.load() and not deckShows(ComfyActions) and not comfyPending():
        sleep(CachePollMs)
        continue
      let turboActive = isHighSteelTurboActive()
      let (rachaHsRunning, monoHsRunning) = localContainers()
      let monoUnlocked = isMonofuelGocryptfsUnlocked()
      let obs = ComfyObservation(
        rachaHighSteel: ComfyInstanceObservation(
          observed: true,
          running: rachaHsRunning,
          ready: rachaHsRunning and isLocalComfyHttpReady(RachaComfyPort),
          blockedByTurbo: not rachaHsRunning and turboActive),
        rachaAzem: probeAzemComfyHttp(RachaComfyPort),
        monofuelHighSteel: ComfyInstanceObservation(
          observed: true,
          running: monoHsRunning,
          ready: monoHsRunning and isLocalComfyHttpReady(MonofuelComfyPort),
          blockedByTurbo: not monoHsRunning and turboActive,
          locked: not monoHsRunning and not monoUnlocked),
        monofuelAzem: probeAzemComfyHttp(MonofuelComfyPort))
      publishComfyObservation(obs)
    except CatchableError as error:
      let failed = ComfyInstanceObservation(observed: true, error: error.msg)
      publishComfyObservation(ComfyObservation(
        rachaHighSteel: failed, rachaAzem: failed,
        monofuelHighSteel: failed, monofuelAzem: failed))
    for _ in 0..<ComfyPollMs div WorkerPollMs:
      if shouldStop(): break
      sleep(WorkerPollMs)

proc serveState*(server: LocalServer) =
  ## Service subscribers without blocking action workers or retaining update history.
  defer: viewerListening.store(false)
  var
    previous = ""
    lastSent = 0'i64
  while not shouldStop():
    publishRachaDesktopObservation(running = isRachaDesktopRunning())
    publishRachaGardenObservation(running = isRachaGardenRunning())
    var newSubscriber = false
    for request in server.pollRequests():
      if request.message{"type"}.getStr() == "subscribe":
        request.peer.subscribed = true
        newSubscriber = true
      elif request.message{"type"}.getStr().startsWith("config."):
        request.peer.queueMessage(processConfigRequest(request.message))
      elif request.message{"type"}.getStr() == DeckNavigationRequest:
        request.peer.queueMessage(processDeckNavigationRequest(request.message))
      elif request.message{"type"}.getStr() == InputDeckRequest:
        try:
          let keyNode = request.message{"key"}
          if keyNode.isNil or keyNode.kind != JInt:
            raise newException(ValueError, "Deck key must be an integer from 1 to 15.")
          let
            key = keyNode.getInt()
            reply = triggerVirtualDeckKey(key)
          flashDeckKey(key - 1)
          request.peer.queueMessage(reply)
        except IOError, ValueError:
          request.peer.queueMessage(%*{"version": ProtocolVersion, "type": "result",
            "ok": false, "error": getCurrentExceptionMsg()})
      elif request.message{"type"}.getStr() == InputMixerRequest:
        try:
          let noteNode = request.message{"note"}
          if noteNode.isNil or noteNode.kind != JInt:
            raise newException(ValueError, "Mixer note must be an integer from 1 to 12.")
          let
            note = noteNode.getInt()
            reply = triggerVirtualMixerButton(note)
          flashMixerButton(note)
          request.peer.queueMessage(reply)
        except IOError, ValueError:
          request.peer.queueMessage(%*{"version": ProtocolVersion, "type": "result",
            "ok": false, "error": getCurrentExceptionMsg()})
      elif request.message{"type"}.getStr() == InputFaderRequest:
        try:
          let
            indexNode = request.message{"index"}
            valueNode = request.message{"value"}
          if indexNode.isNil or indexNode.kind != JInt or indexNode.getInt() notin 0..3:
            raise newException(ValueError, "Fader index must be an integer from 0 to 3.")
          if valueNode.isNil or valueNode.kind != JInt or valueNode.getInt() notin 0..127:
            raise newException(ValueError, "Fader value must be an integer from 0 to 127.")
          let
            index = indexNode.getInt()
            value = valueNode.getInt()
            event = MidiEvent(kind: ControlChange, controller: MasterFaderController + index, value: value)
          observeMidi([event])
          queueActions([event])
          request.peer.queueMessage(%*{"version": ProtocolVersion, "type": "result",
            "ok": true, "index": index, "value": value})
        except IOError, ValueError:
          request.peer.queueMessage(%*{"version": ProtocolVersion, "type": "result",
            "ok": false, "error": getCurrentExceptionMsg()})
      elif request.message{"type"}.getStr() == "obs.status":
        request.peer.queueMessage(%*{"version": ProtocolVersion, "type": "result",
          "ok": true, "obs": readObsStatus()})
      elif request.message{"type"}.getStr() == "obs.command":
        try:
          let id = queueObsOperation(request.message{"operation"}.getStr())
          request.peer.queueMessage(%*{"version": ProtocolVersion, "type": "result",
            "ok": true, "queued": true, "id": id})
        except IOError, ValueError:
          request.peer.queueMessage(%*{"version": ProtocolVersion, "type": "result",
            "ok": false, "error": getCurrentExceptionMsg()})
      else: request.peer.close()
    let listening = server.hasSubscribers()
    viewerListening.store(listening)
    if listening:
      let snapshot = readKnobbyState()
      let encoded = encodeState(snapshot)
      encoded["updatedMs"] = %0
      let content = $encoded
      if newSubscriber or content != previous or monotonicMs() - lastSent >= HeartbeatMs:
        encoded["updatedMs"] = %snapshot.updatedMs
        server.broadcast(%*{"version": ProtocolVersion, "type": "state", "state": encoded})
        previous = content
        lastSent = monotonicMs()
    sleep(StateIntervalMs)

proc runStateServer() {.thread.} =
  ## Retry optional IPC startup failures independently of physical controls.
  var lastError = ""
  while not shouldStop():
    try:
      let server = newLocalServer(runtimePath("knobby", "daemon.sock"))
      defer: server.close()
      serveState(server)
    except CatchableError as error:
      if error.msg != lastError:
        stderr.writeLine("GUI state socket unavailable: " & error.msg)
        lastError = error.msg
      sleep(RetryMs)

proc runPersistence(saved: FaderPositions) {.thread.} =
  ## Own optional cache I/O independently of MIDI ingestion, actions, and IPC.
  var
    writer = newFaderCacheWriter(faderCachePath(), saved, monotonicMs())
    lastError = ""
  proc save(force = false) =
    ## Report cache failures without stopping controls or logging identical errors repeatedly.
    try:
      writer.flush(readFaderPositions(), monotonicMs(), force)
    except IOError, OSError:
      let message = getCurrentExceptionMsg()
      if message != lastError:
        stderr.writeLine("Fader cache unavailable: " & message)
        lastError = message
  while not persistenceStopping.load():
    save()
    sleep(CachePollMs)
  save(force = true)

proc runCieldalaes() {.thread.} =
  ## Keep bounded network probes independent of Deck input and local Turbo.
  while not shouldStop():
    pollCieldalaes(viewerListening.load() or deckShows({HippoCieldalaesAction}))
    sleep(CachePollMs)

proc runFastAbsorb() {.thread.} =
  ## Keep Switchyard fast-absorb HTTP probes and toggles off the Deck input loop.
  while not shouldStop():
    pollFastAbsorb(viewerListening.load() or deckShows({SwitchyardFastAbsorbAction}))
    sleep(CachePollMs)

proc runAfterDark() {.thread.} =
  ## Keep Azem After Dark :1237 HTTP probes and SSH triggers off the Deck input loop.
  while not shouldStop():
    pollAfterDark(viewerListening.load() or deckShows({AfterDarkAction}))
    sleep(CachePollMs)

proc startDeviceWorkers*() =
  ## Start independently owned device, action, observation, and IPC workers.
  let paths = newButtonPaths()
  initializeButtons(paths, ButtonServices(
    prepare: proc (config: JsonNode): JsonNode {.gcsafe.} =
      ## Prepare all artwork independently of the active input and display loops.
      try:
        result = prepareButtonMedia(config, paths.configDir, paths.preparedDirectory(), knobbyFontPath())
      except MediaError as error:
        var failure = newException(ButtonConfigError, error.msg)
        failure.field = error.field
        raise failure,
    importAsset: proc (source: string): string {.gcsafe.} =
      ## Copy source artwork into the shared immutable asset directory.
      try:
        result = importButtonAsset(source, paths.configDir)
      except MediaError as error:
        var failure = newException(ButtonConfigError, error.msg)
        failure.field = error.field
        raise failure,
    maintain: proc () {.gcsafe.} =
      ## Reclaim old prepared files only after a successful configuration operation.
      let report = cleanPreparedCache(paths.preparedDirectory(), paths.manifestDirectory())
      for message in report.errors:
        stderr.writeLine("Button cache maintenance failed: " & message)))
  startButtonWorker()
  var saved = UnknownFaders
  try:
    saved = loadFaderCache(faderCachePath())
  except IOError, OSError, ValueError:
    stderr.writeLine("Fader cache ignored: " & getCurrentExceptionMsg())
  initializeState($getCurrentProcessId() & "-" & $nowMs(), saved)
  startObsWorker()
  startDiscordWorker()
  startDiscordCallsWorker()
  pending = emptyActions()
  persistenceStopping.store(false)
  createThread(actionThread, runActions)
  createThread(faderThread, runFaders)
  createThread(deckThread, runDeck)
  createThread(audioThread, runAudio)
  createThread(cielThread, runCieldalaes)
  createThread(fastAbsorbThread, runFastAbsorb)
  createThread(afterDarkThread, runAfterDark)
  createThread(turboThread, runHippoTurbo)
  createThread(comfyThread, runComfy)
  createThread(stateThread, runStateServer)
  createThread(persistenceThread, runPersistence, saved)

proc stopDeviceWorkers*() =
  ## Flush persistence only after ingestion returns, then join the stopped workers.
  requestStop()
  persistenceStopping.store(true)
  joinThread(actionThread)
  joinThread(faderThread)
  joinThread(deckThread)
  joinThread(audioThread)
  joinThread(cielThread)
  joinThread(fastAbsorbThread)
  joinThread(afterDarkThread)
  joinThread(turboThread)
  joinThread(comfyThread)
  joinThread(stateThread)
  joinThread(persistenceThread)
  stopObsWorker()
  stopDiscordWorker()
  stopDiscordCallsWorker()
  stopButtonWorker()
  closeVirtualKeyboard()
