import
  std/[asyncdispatch, json, os, osproc, streams, strtabs, strutils, tables, tempfiles],
  ws,
  obs_client, obs_workspace, obs_targets, minecraft_window, ./fake_obs

const
  MinecraftWindow = "4194307\r\nMinecraft* 1.21.4 - Singleplayer\r\nMinecraft* 1.21.4"
  WikiWindow = "62914561\r\nMinecraft Wiki - Mozilla Firefox\r\nfirefox"
  TerminalWindow = "71303169\r\nfish\r\nAlacritty"
  FirefoxDemoWindow = "83886081\r\nDemo page - Mozilla Firefox\r\nknobby-firefox-demos"
  RetitledDemoWindow = "83886081\r\nAnother page - Mozilla Firefox\r\nknobby-firefox-demos"
  OtherDemoWindow = "92274689\r\nDemo page - Mozilla Firefox\r\nknobby-firefox-demos"
  FirefoxAudioLabel = "knobby-firefox"
  FirefoxProfile = "Firefox Demos"
  SharedProfile = "Demo Recording"
  WowCollection = "WoW Demos"
  WowGameWindow = "100663297\r\nWorld of Warcraft\r\nwow.exe"
  OtherWowWindow = "104857601\r\nWorld of Warcraft\r\nwow.exe"
  WowAudioName = "World of Warcraft"
  WowAmbiguity = "Found 2 WoW clients; refusing to guess."
  WowContamination = "WoW audio name \"World of Warcraft\" also captures World of Warcraft (PID 88)."
  FirefoxIsolationFailure = "Audio label knobby-firefox also captures Firefox (PID 77) outside the Firefox demo."
  MinecraftApp = "Minecraft* 1.21.4"
  MinecraftAudioLabel = "knobby-minecraft-audio"
  JavaApp = "java"
  AmbiguousWindow = "Multiple Minecraft windows are open."
  AudioGuardFailure = "Minecraft audio is not isolated to the game process."
  BridgeBinaryTimeoutMs = 60000
  # Longer than the bridge's periodic resync interval.
  CleanResyncWaitMs = 2500
  PresenceFailure = "Cannot open X display \":0\" to resize Minecraft."
  TracedFailure = PresenceFailure & "\nAsync traceback:\n  obs_workspace.nim(1) runOperation\n" &
    "Exception message: " & PresenceFailure & "\n"

type
  Harness = ref object
    fake: FakeObs
    bridge: ObsBridge
    lines: seq[JsonNode]
    logs: seq[string]
    launches, focuses: int
    running: bool
    minecraftRunning, minecraftSized: bool
    presenceError: string
    prismLaunches, resizes: int
    port: int
    videoTarget, audioTarget: string
    videoError, audioError: string
    firefoxRunning, firefoxSized: bool
    firefoxLaunches, firefoxResizes: int
    firefoxVideo, firefoxVideoError, firefoxAudioError: string
    firefoxPending: bool
    firefoxFocuses: int
    wowRunning, wowSized: bool
    wowResizes: int
    wowVideo, wowVideoError, wowAudio, wowAudioError: string

proc windowItems(values: varargs[string]): JsonNode =
  ## Build xcomposite capture_window property items.
  result = newJArray()
  for value in values:
    result.add(%*{"itemName": value.split("\r\n")[1], "itemValue": value,
      "itemEnabled": true})

proc appItems(names: varargs[string]): JsonNode =
  ## Build application audio property items.
  result = newJArray()
  for name in names:
    result.add(%*{"itemName": name, "itemValue": name, "itemEnabled": true})

proc newHarness(minecraft = true, port = 0, targets = false, present = false): Harness =
  ## Start a fake OBS and a bridge whose effects are recorded.
  ## With targets, exact video and audio targets come from harness fields, and a
  ## non-empty error field makes that hook raise ObsError instead. With present,
  ## OBS and a 1920x1080 Minecraft window are observed from the first status.
  let harness = Harness(fake: newFakeObs("pw"), videoTarget: MinecraftWindow,
    audioTarget: MinecraftAudioLabel, running: present,
    minecraftRunning: present, minecraftSized: present, firefoxVideo: FirefoxDemoWindow,
    wowVideo: WowGameWindow, wowAudio: WowAudioName)
  harness.port = if port == 0: harness.fake.port else: port
  harness.fake.settings["Minecraft Video"] = %*{"capture_window": TerminalWindow}
  harness.fake.settings["Minecraft Audio"] = %*{"TargetName": JavaApp}
  if minecraft:
    harness.fake.items["Minecraft Video"] = windowItems(WikiWindow, MinecraftWindow)
    harness.fake.items["Minecraft Audio"] = appItems(JavaApp, MinecraftApp)
  else:
    harness.fake.items["Minecraft Video"] = windowItems(WikiWindow, TerminalWindow)
    harness.fake.items["Minecraft Audio"] = appItems(JavaApp)
  var hooks: ObsHooks
  hooks.loadSettings = proc (): tuple[url, password: string] {.gcsafe.} =
    ("ws://127.0.0.1:" & $harness.port, "pw")
  hooks.obsRunning = proc (): bool {.gcsafe.} = harness.running
  hooks.launchObs = proc () {.gcsafe.} =
    inc harness.launches
  hooks.focusObs = proc () {.gcsafe.} =
    inc harness.focuses
  hooks.minecraftState = proc (): tuple[running, sized: bool] {.gcsafe.} =
    if harness.presenceError.len > 0:
      raise newException(ObsError, harness.presenceError)
    (harness.minecraftRunning, harness.minecraftSized)
  hooks.launchPrism = proc () {.gcsafe.} =
    inc harness.prismLaunches
  hooks.resizeMinecraft = proc () {.gcsafe.} =
    inc harness.resizes
    harness.minecraftSized = true
  hooks.firefoxState = proc (): tuple[running, sized: bool] {.gcsafe.} =
    (harness.firefoxRunning, harness.firefoxSized)
  hooks.launchFirefox = proc () {.gcsafe.} =
    inc harness.firefoxLaunches
  hooks.resizeFirefox = proc () {.gcsafe.} =
    inc harness.firefoxResizes
    harness.firefoxSized = true
  hooks.firefoxVideoTarget = proc (): string {.gcsafe.} =
    if harness.firefoxVideoError.len > 0:
      raise newException(ObsError, harness.firefoxVideoError)
    harness.firefoxVideo
  hooks.firefoxAudioTarget = proc (): tuple[target: string, pending: bool] {.gcsafe.} =
    if harness.firefoxAudioError.len > 0:
      raise newException(ObsError, harness.firefoxAudioError)
    (FirefoxAudioLabel, harness.firefoxPending)
  hooks.focusFirefox = proc () {.gcsafe.} =
    inc harness.firefoxFocuses
  hooks.wowState = proc (): tuple[running, sized: bool] {.gcsafe.} =
    (harness.wowRunning, harness.wowSized)
  hooks.resizeWow = proc () {.gcsafe.} =
    inc harness.wowResizes
    harness.wowSized = true
  hooks.wowVideoTarget = proc (): string {.gcsafe.} =
    if harness.wowVideoError.len > 0:
      raise newException(ObsError, harness.wowVideoError)
    harness.wowVideo
  hooks.wowAudioTarget = proc (): tuple[target: string, pending: bool] {.gcsafe.} =
    if harness.wowAudioError.len > 0:
      raise newException(ObsError, harness.wowAudioError)
    (harness.wowAudio, harness.wowAudio.len == 0)
  hooks.emit = proc (line: JsonNode) {.gcsafe.} =
    harness.lines.add(line)
  hooks.log = proc (message: string) {.gcsafe.} =
    harness.logs.add(message)
  if targets:
    hooks.videoTarget = proc (): string {.gcsafe.} =
      if harness.videoError.len > 0:
        raise newException(ObsError, harness.videoError)
      harness.videoTarget
    hooks.audioTarget = proc (): string {.gcsafe.} =
      if harness.audioError.len > 0:
        raise newException(ObsError, harness.audioError)
      harness.audioTarget
  harness.bridge = newObsBridge(hooks)
  harness.bridge.start()
  result = harness

proc close(harness: Harness) =
  ## Stop the bridge and fake server.
  ## Driving the dispatcher while a failed assertion unwinds loses that failure,
  ## so the final drain runs only on success.
  harness.bridge.stop()
  harness.fake.stop()
  if getCurrentException() == nil:
    pumpFor(50)

proc resultFor(harness: Harness, id: int): JsonNode =
  ## Wait for the result line of one command.
  let found = pump(proc (): bool =
    for line in harness.lines:
      if line["type"].getStr() == "result" and line["id"] == %id:
        return true)
  doAssert found, "no result for command " & $id
  for line in harness.lines:
    if line["type"].getStr() == "result" and line["id"] == %id:
      return line

proc command(harness: Harness, id: int, operation: string): JsonNode =
  ## Submit one stdin command line and wait for its result.
  harness.bridge.submitLine($(%*{"id": id, "operation": operation}))
  result = harness.resultFor(id)

proc waitStatus(harness: Harness, check: proc (status: ObsStatus): bool): bool =
  ## Wait until the bridge status satisfies check.
  pump(proc (): bool = check(harness.bridge.status))

proc ready(harness: Harness): bool =
  ## Wait for a connected, resynced, ready workspace.
  harness.waitStatus(proc (status: ObsStatus): bool =
    status.connected and status.workspaceReady and status.minecraftReady)

proc testRecordWithActualState() =
  ## Bind Minecraft, start and stop recording from actual state, and report events.
  let harness = newHarness()
  defer: harness.close()
  doAssert harness.ready()
  doAssert harness.fake.settings["Minecraft Video"]["capture_window"].getStr() ==
    MinecraftWindow
  doAssert harness.fake.settings["Minecraft Audio"]["TargetName"].getStr() ==
    MinecraftApp
  doAssert harness.bridge.status.micMuted
  doAssert harness.command(1, "recordToggle")["ok"].getBool()
  doAssert harness.fake.recording
  doAssert harness.waitStatus(proc (status: ObsStatus): bool =
    status.recording and not status.transitioning)
  doAssert harness.command(2, "pauseToggle")["ok"].getBool()
  doAssert harness.waitStatus(proc (status: ObsStatus): bool = status.paused)
  doAssert harness.command(3, "pauseToggle")["ok"].getBool()
  doAssert harness.waitStatus(proc (status: ObsStatus): bool =
    status.recording and not status.paused)
  doAssert harness.command(4, "recordToggle")["ok"].getBool()
  doAssert not harness.fake.recording
  doAssert harness.waitStatus(proc (status: ObsStatus): bool = not status.recording)
  doAssert harness.fake.count("StartRecord") == 1
  doAssert harness.fake.count("StopRecord") == 1
  doAssert harness.fake.count("ToggleRecord") == 0
  var statusLines = 0
  for line in harness.lines:
    if line["type"].getStr() == "status":
      inc statusLines
      for field in ["connected", "obsRunning", "minecraftRunning", "minecraftSized",
          "workspaceReady", "minecraftReady", "recording", "paused", "micMuted",
          "transitioning"]:
        doAssert line[field].kind == JBool
      doAssert line["error"].kind == JString
  doAssert statusLines > 0

proc statusLines(harness: Harness, first = 0): seq[JsonNode] =
  ## Return emitted status lines from index first onward.
  for line in harness.lines[first .. ^1]:
    if line["type"].getStr() == "status":
      result.add(line)

proc testMinecraft1080Offline() =
  ## Launch Prism without a game, but refuse resizing when a running OBS cannot report output state.
  let harness = newHarness(port = closedPort())
  defer: harness.close()
  doAssert harness.waitStatus(proc (status: ObsStatus): bool = not status.connected)
  doAssert harness.command(1, "minecraft1080")["ok"].getBool()
  doAssert harness.prismLaunches == 1 and harness.resizes == 0
  doAssert not harness.bridge.status.minecraftRunning
  harness.minecraftRunning = true
  harness.running = true
  let refused = harness.command(2, "minecraft1080")
  doAssert not refused["ok"].getBool()
  doAssert "not connected" in refused["error"].getStr(), refused["error"].getStr()
  doAssert harness.prismLaunches == 1 and harness.resizes == 0
  let status = harness.bridge.status
  doAssert status.minecraftRunning and not status.minecraftSized and not status.connected,
    "a command refreshes presence before its result"
  for (id, operation) in [(3, "wow1080"), (4, "firefox1080")]:
    harness.wowRunning = true
    harness.firefoxRunning = true
    doAssert not harness.command(id, operation)["ok"].getBool()
  doAssert harness.wowResizes == 0 and harness.firefoxResizes == 0
  harness.presenceError = TracedFailure
  let failed = harness.command(5, "minecraft1080")
  doAssert not failed["ok"].getBool()
  doAssert failed["error"].getStr() == PresenceFailure
  doAssert harness.prismLaunches == 1 and harness.resizes == 0
  doAssert harness.launches == 0 and harness.focuses == 0
  doAssert harness.fake.requests.len == 0

proc testResizesWithObsClosed() =
  ## Resize all three existing clients with OBS closed, without launching or sending OBS requests.
  let harness = newHarness(port = closedPort())
  defer: harness.close()
  doAssert harness.waitStatus(proc (status: ObsStatus): bool = not status.connected)
  harness.minecraftRunning = true
  harness.firefoxRunning = true
  harness.wowRunning = true
  harness.running = true
  doAssert harness.waitStatus(proc (status: ObsStatus): bool = status.obsRunning)
  harness.running = false
  doAssert harness.bridge.status.obsRunning
  for index, operation in ["minecraft1080", "firefox1080", "wow1080"]:
    let response = harness.command(100 + index, operation)
    doAssert response["ok"].getBool(), operation & ": " & response["error"].getStr()
  doAssert harness.resizes == 1 and harness.firefoxResizes == 1 and harness.wowResizes == 1
  doAssert harness.launches == 0 and harness.prismLaunches == 0 and harness.firefoxLaunches == 0
  doAssert harness.fake.requests.len == 0
  harness.running = true
  harness.minecraftSized = false
  doAssert not harness.bridge.status.obsRunning
  let refused = harness.command(103, "minecraft1080")
  doAssert not refused["ok"].getBool() and "running but not connected" in refused["error"].getStr()
  doAssert harness.resizes == 1, "check actual process presence rather than the cached status"

proc mutations(harness: Harness): int =
  ## Count requests that change OBS setup, outputs, mute, or capture settings.
  for request in ["SetCurrentProfile", "SetCurrentSceneCollection", "SetCurrentProgramScene",
      "StartRecord", "StopRecord", "PauseRecord", "ResumeRecord", "SetInputMute",
      "SetInputSettings", "CreateProfile", "CreateSceneCollection"]:
    result += harness.fake.count(request)

proc firefoxReady(harness: Harness): bool =
  ## Wait for the Firefox Demos pair to be recognized and captured.
  harness.waitStatus(proc (status: ObsStatus): bool =
    status.connected and status.activeProject == "firefox" and status.workspaceReady and
      status.captureReady and not status.minecraftReady)

proc respondMalformed(field: string): FakeOverride =
  ## Answer one status request with a wrongly typed or missing field.
  result = proc (socket: WebSocket, requestType, requestId: string,
      data: JsonNode): Future[bool] {.async, gcsafe.} =
    if requestType == field:
      let body = if field == "GetRecordStatus": %*{"outputActive": "no", "outputPaused": false}
        else: %*{"outputActive": false}
      await socket.respond(requestType, requestId, body)
      result = true

proc testUnknownPairRecordsHumanScene() =
  ## A half-matching pair is unrecognized: its own scene records as is, with no
  ## capture binding, setup change, or microphone control.
  let harness = newHarness(targets = true)
  defer: harness.close()
  harness.fake.profile = FirefoxProfile
  doAssert harness.waitStatus(proc (status: ObsStatus): bool =
    status.connected and "not a known setup" in status.error and status.customScene)
  let status = harness.bridge.status
  doAssert status.activeProject == "" and not status.workspaceReady and not status.captureReady
  doAssert not harness.command(1, "micToggle")["ok"].getBool()
  doAssert not harness.command(2, "pauseToggle")["ok"].getBool()
  doAssert harness.mutations() == 0
  doAssert harness.command(3, "recordToggle")["ok"].getBool()
  doAssert harness.fake.recording and harness.fake.programScene == ObsSceneName
  doAssert harness.command(4, "pauseToggle")["ok"].getBool() and harness.fake.paused
  doAssert harness.command(5, "recordToggle")["ok"].getBool() and not harness.fake.recording
  for request in ["SetInputSettings", "SetInputMute", "SetCurrentProfile",
      "SetCurrentSceneCollection", "SetCurrentProgramScene"]:
    doAssert harness.fake.count(request) == 0, request

proc testFirefox1080Offline() =
  ## Launch, focus or resize the dedicated demo with OBS closed while preserving setup prerequisites.
  let harness = newHarness(port = closedPort())
  defer: harness.close()
  doAssert harness.waitStatus(proc (status: ObsStatus): bool = not status.connected)
  doAssert harness.command(1, "firefox1080")["ok"].getBool()
  doAssert harness.firefoxLaunches == 1 and harness.firefoxResizes == 0
  harness.firefoxRunning = true
  doAssert harness.waitStatus(proc (status: ObsStatus): bool =
    status.firefoxRunning and not status.firefoxSized)
  let resized = harness.command(2, "firefox1080")
  doAssert resized["ok"].getBool(), resized["error"].getStr()
  doAssert harness.firefoxLaunches == 1 and harness.firefoxResizes == 1
  harness.firefoxSized = true
  doAssert harness.command(3, "firefox1080")["ok"].getBool()
  doAssert harness.firefoxFocuses == 1 and harness.firefoxResizes == 1
  for (id, operation) in [(4, "selectFirefox"), (5, "selectMinecraft"), (6, "selectWow")]:
    let response = harness.command(id, operation)
    doAssert not response["ok"].getBool() and "not connected" in response["error"].getStr()
  let absent = harness.command(7, "wow1080")
  doAssert not absent["ok"].getBool() and "not open" in absent["error"].getStr()
  doAssert harness.prismLaunches == 0 and harness.resizes == 0 and harness.wowResizes == 0
  doAssert harness.fake.requests.len == 0

proc wowReady(harness: Harness): bool =
  ## Wait for the WoW Demos pair to be recognized and captured.
  harness.waitStatus(proc (status: ObsStatus): bool =
    status.connected and status.activeProject == "wow" and status.workspaceReady and
      status.captureReady and not status.minecraftReady)

proc testGuardedResize() =
  ## Resize Minecraft, Firefox, and WoW only after a fresh read shows every output idle.
  let harness = newHarness(targets = true)
  defer: harness.close()
  harness.minecraftRunning = true
  harness.firefoxRunning = true
  harness.wowRunning = true
  doAssert harness.ready()
  let operations = ["minecraft1080", "firefox1080", "wow1080"]
  var id = 0
  proc resizes(): int = harness.resizes + harness.firefoxResizes + harness.wowResizes
  for (field, text) in [("recording", "recording"), ("paused", "recording"),
      ("streaming", "streaming"), ("reconnecting", "streaming")]:
    case field
    of "recording": harness.fake.recording = true
    of "paused":
      harness.fake.recording = true
      harness.fake.paused = true
    of "streaming": harness.fake.streaming = true
    else: harness.fake.reconnecting = true
    for operation in operations:
      inc id
      let refused = harness.command(id, operation)
      doAssert not refused["ok"].getBool() and text in refused["error"].getStr(),
        field & " " & operation & ": " & refused["error"].getStr()
    harness.fake.recording = false
    harness.fake.paused = false
    harness.fake.streaming = false
    harness.fake.reconnecting = false
  harness.fake.override = respondMalformed("GetRecordStatus")
  for operation in operations:
    inc id
    let malformed = harness.command(id, operation)
    doAssert not malformed["ok"].getBool() and "lacks" in malformed["error"].getStr()
  harness.fake.override = nil
  doAssert resizes() == 0
  for operation in operations:
    inc id
    doAssert harness.command(id, operation)["ok"].getBool(), operation
  doAssert harness.resizes == 1 and harness.firefoxResizes == 1 and harness.wowResizes == 1
  doAssert harness.waitStatus(proc (status: ObsStatus): bool =
    status.minecraftSized and status.firefoxSized and status.wowSized)
  doAssert harness.statusLines()[^1]["wowSized"].getBool()
  doAssert harness.prismLaunches == 0 and harness.firefoxLaunches == 0
  doAssert harness.mutations() == harness.fake.count("SetInputSettings"),
    "resizing never changes OBS outputs or setups"

proc testRecordWithoutDemoWindow() =
  ## Record the current Firefox scene without requiring or changing its managed window.
  let harness = newHarness(targets = true)
  defer: harness.close()
  doAssert harness.ready()
  doAssert harness.command(1, "selectFirefox")["ok"].getBool()
  doAssert harness.firefoxReady()
  harness.firefoxVideoError = "The Firefox demo window is not open."
  doAssert harness.waitStatus(proc (status: ObsStatus): bool =
    status.connected and "not open" in status.error)
  let writes = harness.fake.count("SetInputSettings")
  let sceneWrites = harness.fake.count("SetCurrentProgramScene")
  let response = harness.command(2, "recordToggle")
  doAssert response["ok"].getBool(), response["error"].getStr()
  doAssert harness.fake.count("StartRecord") == 1 and harness.fake.recording
  doAssert harness.fake.programScene == "Firefox"
  doAssert harness.fake.count("SetCurrentProgramScene") == sceneWrites
  doAssert harness.fake.count("SetInputSettings") == writes
  doAssert harness.launches == 0 and harness.firefoxLaunches == 0

proc testFirefoxRecordingDirectory() =
  ## Persist the Firefox destination, restoring the shared profile's own path on other setups.
  let harness = newHarness(targets = true)
  defer: harness.close()
  let firefoxDirectory = getHomeDir() / "Videos/Firefox-Demos"
  harness.fake.profiles.add(SharedProfile)
  harness.fake.profile = SharedProfile
  harness.fake.recordDirectories[SharedProfile] = "/recordings/my-shared-path"
  doAssert harness.ready()
  doAssert harness.command(1, "selectFirefox")["ok"].getBool()
  doAssert harness.fake.recordDirectories[SharedProfile] == firefoxDirectory
  doAssert harness.fake.recordDirectories.getOrDefault(ObsProfileName) == ""
  let changes = harness.fake.count("SetRecordDirectory")
  harness.fake.dropConnections()
  doAssert pump(proc (): bool = harness.fake.identifies >= 2 and harness.bridge.status.connected)
  doAssert harness.firefoxReady()
  doAssert harness.fake.count("SetRecordDirectory") == changes
  doAssert harness.command(2, "selectWow")["ok"].getBool()
  doAssert harness.fake.recordDirectories[SharedProfile] == "/recordings/my-shared-path"
  doAssert harness.command(3, "selectFirefox")["ok"].getBool()
  doAssert harness.fake.recordDirectories[SharedProfile] == firefoxDirectory
  harness.fake.collection = "My custom collection"
  doAssert harness.command(103, "recordToggle")["ok"].getBool()
  doAssert harness.fake.recordDirectories[SharedProfile] == "/recordings/my-shared-path"
  doAssert harness.command(104, "recordToggle")["ok"].getBool()
  harness.fake.collection = FirefoxProfile
  doAssert harness.command(105, "selectFirefox")["ok"].getBool()
  harness.fake.recordDirectories[SharedProfile] = "/recordings/changed-while-streaming"
  harness.fake.streaming = true
  let before = harness.fake.count("SetRecordDirectory")
  let blocked = harness.command(4, "recordToggle")
  doAssert not blocked["ok"].getBool() and "outputs are active" in blocked["error"].getStr()
  doAssert harness.fake.count("StartRecord") == 1
  doAssert harness.fake.count("SetRecordDirectory") == before
  harness.fake.streaming = false
  harness.fake.override = proc (socket: WebSocket, requestType, requestId: string,
      data: JsonNode): Future[bool] {.async, gcsafe.} =
    if requestType == "SetRecordDirectory":
      await socket.respond(requestType, requestId, ok = false, code = 500, comment = "Folder is read-only.")
      result = true
  let failed = harness.command(5, "recordToggle")
  doAssert not failed["ok"].getBool() and "Folder is read-only" in failed["error"].getStr()
  doAssert harness.bridge.status.recordError.contains("Folder is read-only")
  doAssert harness.fake.count("StartRecord") == 1
  harness.fake.override = nil
  let startAt = harness.fake.requests.len
  doAssert harness.command(6, "recordToggle")["ok"].getBool()
  doAssert harness.fake.recordDirectories[SharedProfile] == firefoxDirectory
  let requests = harness.fake.requests[startAt..^1]
  doAssert requests.find("SetRecordDirectory") < requests.find("StartRecord")
  doAssert harness.bridge.status.recordError.len == 0
  let activeWrites = harness.fake.count("SetRecordDirectory")
  doAssert harness.command(7, "recordToggle")["ok"].getBool()
  doAssert harness.fake.count("SetRecordDirectory") == activeWrites

proc main() =
  ## Exercise the OBS recording, destination and resize regressions reported by Monofuel.
  testRecordWithActualState()
  testUnknownPairRecordsHumanScene()
  testRecordWithoutDemoWindow()
  testFirefoxRecordingDirectory()
  testResizesWithObsClosed()
  testGuardedResize()
  testMinecraft1080Offline()
  testFirefox1080Offline()

when isMainModule:
  main()
