import
  std/[atomics, json, locks, os, osproc, streams, strformat, strutils, tables],
  ./[after_dark, audio_outputs, bindings, cieldalaes, common, controls_state, discord_calls,
    discord_worker, midi_events, obs_worker, overlay_activation, overlay_state, runtime,
    switchyard_absorb, uinput_keys]

export bindings.isSteamGame

const
  MaxMidiValue = 127
  FaderSnapLow = 2
  FaderSnapHigh = 125
  FaderDeadband = 1
  NewSinkInputEvent = "Event 'new' on sink-input"
  NewStreamSettleMs = 100
  StreamWatcherRetryMs = 1000
  FfxivProcessPattern = "ffxiv_dx11.exe"
  FfxivWindowTitle = "FINAL FANTASY XIV"
  MonitorSourceSuffix = ".monitor"
  MutedReport = "Mute: yes"

type
  Dispatcher* = ref object
    lastFaderValues*: Table[int, int]

var
  volumeLock: Lock
  rememberedPercents: array[4, int]
  rememberedKnown: array[4, bool]
  streamWatcherThread: Thread[void]
  audioChanged*: Atomic[bool]

initLock(volumeLock)

proc newDispatcher*(): Dispatcher =
  ## Create a dispatcher with no fader state.
  result = Dispatcher()

proc faderPercent*(value: int): int =
  ## Convert a MIDI fader value to a volume percentage with endpoint snapping.
  if value <= FaderSnapLow:
    return 0
  if value >= FaderSnapHigh:
    return 100
  result = value * 100 div MaxMidiValue

proc shouldApplyFader*(lastValue, newValue: int): bool =
  ## Decide whether a fader event is significant enough to apply, ignoring
  ## single-step jitter while keeping the snapped endpoints reachable.
  if lastValue < 0:
    return true
  if faderPercent(newValue) != faderPercent(lastValue) and
      (newValue <= FaderSnapLow or newValue >= FaderSnapHigh):
    return true
  result = abs(newValue - lastValue) > FaderDeadband

proc setMasterVolume(percent: int) =
  ## Set the default sink volume using pactl.
  discard runAudioCommand(
    "pactl",
    @["set-sink-volume", "@DEFAULT_SINK@", fmt"{percent}%"]
  )

proc streamMatches*(stream: AudioOutputStream, appNames: openArray[string],
    includeGames: bool): bool =
  ## Apply the shared executable-aware browser and existing application/game rules.
  result = matchesAudioTarget(stream.appName, stream.processBinary, stream.mediaRole,
    false, appNames, includeGames)
  if not result and includeGames:
    result = isSteamGame(stream.processId)

proc appVolumeRequests*(streams: openArray[AudioOutputStream], appNames: openArray[string],
    includeGames: bool, percent: int): seq[tuple[id: string, percent: int]] =
  ## Plan the same stream writes for direct moves and remembered levels on later streams.
  for stream in streams:
    if streamMatches(stream, appNames, includeGames):
      result.add((stream.id, percent))

proc setAppVolume(appNames: openArray[string], includeGames: bool, percent: int) =
  ## Execute only the shared plan, whether called by a direct move or stream restoration.
  for request in appVolumeRequests(listAudioOutputStreams(), appNames, includeGames, percent):
    discard runAudioCommand("pactl",
      @["set-sink-input-volume", request.id, fmt"{request.percent}%"])

proc isNewSinkInputEvent*(line: string): bool =
  ## Report whether a pactl subscribe line announces a new sink input.
  result = NewSinkInputEvent in line

proc applyRememberedFaderLevels() =
  ## Serialize restoration with direct moves and read current remembered levels.
  withLock volumeLock:
    for (controller, _, apps, includeGames) in AppFaderBindings:
      let index = controller - MasterFaderController
      if rememberedKnown[index]:
        setAppVolume(apps, includeGames, rememberedPercents[index])

proc watchForNewStreams() {.thread.} =
  ## Restore current fader levels when new streams appear.
  while not shouldStop():
    let subscriber = spawnCommand("pactl", @["subscribe"])
    var line: string
    while subscriber.outputStream.readLine(line):
      if " on sink" in line or " on source " in line or " on server " in line:
        audioChanged.store(true)
      if isNewSinkInputEvent(line):
        sleep(NewStreamSettleMs)
        try:
          applyRememberedFaderLevels()
        except OSError as error:
          echo "Audio stream restoration failed: " & error.msg
    discard waitForExit(subscriber)
    close(subscriber)
    sleep(StreamWatcherRetryMs)

proc startStreamWatcher*() =
  ## Start the background thread that applies remembered fader levels to
  ## streams created after the fader last moved.
  createThread(streamWatcherThread, watchForNewStreams)

proc launchDetached(command: string) =
  ## Launch an independent user service, passing command text as data to its shell.
  discard runAudioCommand("systemd-run", @["--user", "--collect", "--quiet",
    "--property=Type=exec", "--property=StandardInput=null",
    "--property=StandardOutput=null", "--property=StandardError=null",
    "--", "/bin/sh", "-c", command])

proc applyFader(dispatcher: Dispatcher, controller, value: int) =
  ## Apply a fader movement to its bound volume target.
  var label = ""
  var apps: seq[string]
  var steamGames = false
  var bound = controller == MasterFaderController
  for (faderController, faderLabel, faderApps, faderSteamGames) in AppFaderBindings:
    if faderController == controller:
      bound = true
      label = faderLabel
      apps = faderApps
      steamGames = faderSteamGames
  if bound:
    let lastValue = dispatcher.lastFaderValues.getOrDefault(controller, -1)
    if shouldApplyFader(lastValue, value):
      let percent = faderPercent(value)
      try:
        withLock volumeLock:
          if apps.len == 0 and not steamGames:
            setMasterVolume(percent)
            echo fmt"Fader {controller}: master volume -> {percent}%"
          else:
            let index = controller - MasterFaderController
            rememberedPercents[index] = percent
            rememberedKnown[index] = true
            setAppVolume(apps, steamGames, percent)
            echo fmt"Fader {controller}: {label} volume -> {percent}%"
          dispatcher.lastFaderValues[controller] = value
      except OSError as error:
        echo fmt"Fader {controller}: audio update failed: {error.msg}"


proc parseSourceNames*(output: string): seq[string] =
  ## Parse source names from `pactl list short sources`, skipping the monitor
  ## sources that mirror output sinks.
  for line in output.splitLines():
    let columns = line.strip().split('\t')
    if columns.len >= 2 and not columns[1].endsWith(MonitorSourceSuffix):
      result.add(columns[1])

proc isMuteReported*(output: string): bool =
  ## Report whether `pactl get-source-mute` output says the source is muted.
  result = MutedReport in output

proc toggleMicMute() =
  ## Toggle mute on every real input source at once, keyed off the BenQ
  ## monitor mic's state so the mics never drift out of sync.
  let muteRaw = runAudioCommand("pactl", @["get-source-mute", BenqMicSource])
  let target = if isMuteReported(muteRaw): "0" else: "1"
  let sourcesRaw = runAudioCommand("pactl", @["list", "short", "sources"])
  for source in parseSourceNames(sourcesRaw):
    discard runAudioCommand("pactl", @["set-source-mute", source, target])
  let stateLabel = if target == "1": "muted" else: "unmuted"
  echo fmt"Button 11: all mics {stateLabel}"

proc isFfxivRunning(): bool =
  ## Check whether the FFXIV game process is running.
  let (_, exitCode) = runShellCommand("pgrep -f " & FfxivProcessPattern)
  result = exitCode == 0

proc launchFfxiv() =
  ## Launch FFXIV through Steam, or focus the game window when it is already
  ## running so Steam does not fail silently on a second launch.
  if isFfxivRunning():
    echo "FFXIV already running; focusing its window."
    discard runCommand("wmctrl", @["-a", FfxivWindowTitle])
  else:
    echo fmt"Launching FFXIV: {FfxivLaunchCommand}"
    launchDetached(FfxivLaunchCommand)

proc openDiscord() =
  ## Focus the Discord window by its exact WM_CLASS, or start the installed
  ## client detached; this is the only path that launches Discord.
  let window = discordWindowId(runAudioCommand("wmctrl", @["-lx"]))
  if window.len > 0:
    discard runAudioCommand("wmctrl", @["-i", "-a", window])
  else:
    echo fmt"Launching Discord: {DiscordLaunchCommand}"
    launchDetached(DiscordLaunchCommand)

const
  HippoLeapServiceName* = "hippo-leap.service"
  FfxivMcpServiceName* = "ffxiv-mcp.service"
  HippoLeapDrainUrl* = "http://127.0.0.1:1235/admin/drain"
  SteamVrProcessNames* = ["vrstartup", "vrstartup.sh", "vrserver", "vrcompositor", "vrmonitor"]
  VrProcessNames* = ["vrstartup", "vrstartup.sh", "vrserver", "vrcompositor",
    "vrmonitor", "wivrn-server", "monado-service"]
  SteamVrLaunchCommand* = "steam steam://rungameid/250820"
  SteamVrStopCommand* =
    "pkill -TERM -x vrmonitor 2>/dev/null || true; " &
    "pkill -TERM -x vrserver 2>/dev/null || true; " &
    "pkill -TERM -x vrstartup 2>/dev/null || true; " &
    "for _ in 1 2 3 4 5; do " &
    "pgrep -x vrserver >/dev/null 2>&1 || pgrep -x vrcompositor >/dev/null 2>&1 || " &
    "pgrep -x vrmonitor >/dev/null 2>&1 || pgrep -x vrstartup >/dev/null 2>&1 || exit 0; " &
    "sleep 1; done; " &
    "pkill -KILL -x vrcompositor 2>/dev/null || true; " &
    "pkill -KILL -x vrserver 2>/dev/null || true; " &
    "pkill -KILL -x vrmonitor 2>/dev/null || true; " &
    "pkill -KILL -x vrstartup 2>/dev/null || true"
  RachaComfyContainer* = "racha-comfyui"
  MonofuelComfyContainer* = "code_amd-comfyui-1"
  MonofuelComfyRoot* = "/mnt/steel-chest/Monolab/Home/monofuel/Documents/AI/comfyui"
  AzemSshTarget* = "monofuel@10.11.2.22"
  AzemComfyHost* = "10.11.2.22"
  RachaComfyPort* = 8188
  MonofuelComfyPort* = 8189
  RachaDesktopCtlPath = "/home/monofuel/.local/bin/racha-desktop-ctl"
  RachaDesktopCmdPrefix = RachaDesktopCtlPath & " cmd "

proc isLocalDockerRunning*(containerName: string): bool =
  ## Report whether a local Docker container on high-steel is currently running.
  let (outText, code) = runShellCommand(
    "docker container inspect -f '{{.State.Running}}' " & quoteShell(containerName) & " 2>/dev/null")
  code == 0 and outText.strip() == "true"

proc isMonofuelGocryptfsUnlocked*(): bool =
  ## Report whether Monofuel's encrypted ComfyUI input and output mounts are unlocked.
  let (_, inCode) = runShellCommand("findmnt -rn -M " & MonofuelComfyRoot & "/input -t fuse.gocryptfs >/dev/null 2>&1")
  if inCode != 0: return false
  let (_, outCode) = runShellCommand("findmnt -rn -M " & MonofuelComfyRoot & "/output -t fuse.gocryptfs >/dev/null 2>&1")
  outCode == 0

proc isRachaPidRunning(pidName: string): bool =
  ## Check whether a Racha Desktop or Garden process is alive via its XDG runtime PID file.
  let runtimeDir = getEnv("XDG_RUNTIME_DIR", "/tmp")
  let pidPath = runtimeDir / pidName
  if not fileExists(pidPath):
    return false
  try:
    let pid = readFile(pidPath).strip()
    if pid.len == 0:
      return false
    let cmdPath = "/proc" / pid / "cmdline"
    fileExists(cmdPath) and "racha_desktop" in readFile(cmdPath)
  except CatchableError:
    false

proc isRachaDesktopRunning*(): bool =
  ## Check whether Racha Desktop Mate is alive via its XDG runtime PID file and /proc cmdline.
  isRachaPidRunning("racha_desktop.pid")

proc isRachaGardenRunning*(): bool =
  ## Check whether the 3-monitor Japanese garden wallpaper is alive via its XDG runtime PID file.
  isRachaPidRunning("racha_garden.pid")

proc isSteamVrProcessName*(comm: string): bool =
  ## Report whether a Linux /proc comm name identifies a live SteamVR process.
  comm.strip() in SteamVrProcessNames

proc isVrProcessName*(comm: string): bool =
  ## Report whether a Linux /proc comm name identifies an active VR runtime process.
  comm.strip() in VrProcessNames

proc hasLiveProc(names: openArray[string]): bool {.gcsafe.} =
  ## Scan /proc for a live process whose comm name is in names without spawning external commands.
  try:
    for kind, entry in walkDir("/proc"):
      if kind != pcDir:
        continue
      let pidName = entry.lastPathPart
      if pidName.len == 0 or not allCharsInSet(pidName, Digits):
        continue
      if processName(entry).strip() notin names: continue
      try:
        let cmdPath = entry / "cmdline"
        if fileExists(cmdPath) and readFile(cmdPath).len > 0:
          return true
      except CatchableError:
        discard
  except CatchableError:
    discard
  false

proc isSteamVrRunning*(): bool {.gcsafe.} =
  ## Scan /proc for live SteamVR processes without spawning external commands.
  hasLiveProc(SteamVrProcessNames)

proc isHighSteelVrRunning*(): bool {.gcsafe.} =
  ## Scan /proc for live VR runtime processes without spawning external commands.
  hasLiveProc(VrProcessNames)

proc isHighSteelComfyRunning*(): bool =
  ## Report whether either Racha or personal Monofuel ComfyUI is running on high-steel.
  isLocalDockerRunning(RachaComfyContainer) or isLocalDockerRunning(MonofuelComfyContainer)

proc isHighSteelTurboActive*(): bool =
  ## Report whether high-steel's HippoLeap Turbo service is active, starting, or draining.
  let (stateOut, _) = runShellCommand("systemctl --user show -p ActiveState --value " & HippoLeapServiceName)
  stateOut.strip() in ["active", "activating", "reloading", "deactivating"]

proc stopHippoTurbo*(reason = "") {.gcsafe.} =
  ## Gracefully drain and stop high-steel's HippoLeap Turbo systemd user service.
  if reason.len > 0:
    echo fmt"Hippo Turbo ({reason}): draining and stopping {HippoLeapServiceName}"
  else:
    echo fmt"Hippo Turbo: draining and stopping {HippoLeapServiceName}"
  markHippoTurboPending(ptStopping)
  {.cast(gcsafe).}:
    launchDetached(
      "curl -sf --max-time 2 -X POST " & HippoLeapDrainUrl &
      " >/dev/null 2>&1 || true; systemctl --user stop " & HippoLeapServiceName)

proc toggleHippoTurbo() =
  ## Toggle the high-steel HippoLeap Turbo systemd user service with graceful drain on stop.
  let (stateOut, _) = runShellCommand("systemctl --user show -p ActiveState --value " & HippoLeapServiceName)
  let activeState = stateOut.strip()
  if activeState in ["active", "activating", "reloading"]:
    stopHippoTurbo(activeState)
  elif isHighSteelComfyRunning():
    echo "Hippo Turbo blocked: ComfyUI is running on high-steel; stop ComfyUI first."
  elif isHighSteelVrRunning():
    echo "Hippo Turbo blocked: VR is running on high-steel; exit VR first."
  else:
    echo fmt"Hippo Turbo ({activeState}): starting {HippoLeapServiceName}"
    markHippoTurboPending(ptStarting)
    launchDetached("systemctl --user start " & HippoLeapServiceName)

proc toggleHighSteelComfy(actionKind, containerName, startCmd, stopCmd, label: string) =
  ## Toggle one local ComfyUI container on high-steel, blocking start while Hippo Turbo is active.
  if isLocalDockerRunning(containerName):
    echo fmt"{label}: stopping {containerName}"
    markComfyPending(actionKind, ptStopping)
    launchDetached(stopCmd)
  elif isHighSteelTurboActive():
    echo fmt"{label} blocked: HippoLeap Turbo is active on high-steel; stop Turbo first."
  elif actionKind == "comfyMonofuelHighSteel" and not isMonofuelGocryptfsUnlocked():
    echo fmt"{label} blocked: gocryptfs input/output folders are locked."
  else:
    echo fmt"{label}: starting {containerName}"
    markComfyPending(actionKind, ptStarting)
    launchDetached(startCmd)

proc isRemoteComfyRunning(containerName: string, port: int): bool =
  ## Check Azem ComfyUI liveness via fast HTTP probe first, falling back to podman inspect.
  let (_, httpCode) = runShellCommand(
    fmt"curl -sf --max-time 1 http://{AzemComfyHost}:{port}/system_stats >/dev/null 2>&1")
  if httpCode == 0:
    return true
  let (outText, code) = runShellCommand(
    fmt"ssh -o BatchMode=yes -o ConnectTimeout=3 {AzemSshTarget} " &
    quoteShell(fmt"sudo -n podman inspect -f '{{{{.State.Running}}}}' {containerName} 2>/dev/null || true"))
  code == 0 and outText.strip() == "true"

proc toggleAzemComfy(actionKind, containerName: string, port: int, startScript, stopScript, label: string) =
  ## Toggle one ComfyUI container on Azem over non-interactive SSH with immediate pending feedback.
  markComfyPending(actionKind, if comfyCachedRunning(actionKind): ptStopping else: ptStarting)
  if isRemoteComfyRunning(containerName, port):
    echo fmt"{label}: stopping {containerName} on Azem"
    markComfyPending(actionKind, ptStopping)
    launchDetached(fmt"ssh -o BatchMode=yes -o ConnectTimeout=5 {AzemSshTarget} " & quoteShell(stopScript))
  else:
    echo fmt"{label}: starting {containerName} on Azem"
    markComfyPending(actionKind, ptStarting)
    launchDetached(fmt"ssh -o BatchMode=yes -o ConnectTimeout=5 {AzemSshTarget} " & quoteShell(startScript))

proc writeRuntimeCmd(cmdName, payload: string) =
  ## Atomically write one control command into a tmpfs command file in XDG_RUNTIME_DIR.
  let
    runtimeDir = getEnv("XDG_RUNTIME_DIR", "/tmp")
    cmdPath = runtimeDir / cmdName
    tmpPath = cmdPath & "." & $getCurrentProcessId() & ".tmp"
  writeFile(tmpPath, payload.strip() & "\n")
  moveFile(tmpPath, cmdPath)

proc writeRachaGardenCmd*(payload: string) =
  ## Atomically write a control command to the running Japanese garden wallpaper without spawning a shell.
  if not isRachaGardenRunning():
    return
  writeRuntimeCmd("racha_garden.cmd", payload)

proc writeRachaDesktopCmd*(payload: string) =
  ## Atomically deliver a control command to Racha Desktop, syncing outfit commands to Garden when running.
  let trimmed = payload.strip()
  let mateRunning = isRachaDesktopRunning()
  if mateRunning:
    writeRuntimeCmd("racha_desktop.cmd", trimmed)
  if isRachaGardenRunning():
    if trimmed.startsWith("outfit") or (trimmed == "quip" and not mateRunning):
      writeRuntimeCmd("racha_garden.cmd", trimmed)

proc toggleRachaDesktop() =
  ## Toggle Racha Desktop on high-steel with immediate pending feedback and zero extra launch hops.
  if isRachaDesktopRunning():
    echo "Racha Desktop: stopping"
    markRachaDesktopPending(ptStopping)
    writeRuntimeCmd("racha_desktop.cmd", "quit")
  else:
    echo "Racha Desktop: starting"
    markRachaDesktopPending(ptStarting)
    launchDetached(RachaDesktopCtlPath & " exec-mate")

proc toggleRachaGarden() =
  ## Toggle the 3-monitor Japanese garden wallpaper on high-steel with immediate pending feedback.
  if isRachaGardenRunning():
    echo "Racha Garden: stopping"
    markRachaGardenPending(ptStopping)
    writeRachaGardenCmd("quit")
  else:
    echo "Racha Garden: starting"
    markRachaGardenPending(ptStarting)
    launchDetached(RachaDesktopCtlPath & " exec-garden")

proc toggleSteamVr() =
  ## Toggle SteamVR on high-steel with immediate pending feedback and Turbo VRAM handoff.
  if isSteamVrRunning():
    echo "SteamVR: stopping"
    markSteamVrPending(ptStopping)
    launchDetached(SteamVrStopCommand)
  else:
    if isHighSteelTurboActive():
      stopHippoTurbo("SteamVR button")
    echo "SteamVR: starting"
    markSteamVrPending(ptStarting)
    launchDetached(SteamVrLaunchCommand)

proc isFfxivMcpRunning*(): bool =
  ## Report whether ffxiv-mcp.service is currently active or activating.
  let (stateOut, stateCode) = runShellCommand(
    "systemctl --user show -p ActiveState --value " & FfxivMcpServiceName)
  stateCode == 0 and stateOut.strip() in ["active", "activating", "reloading"]

proc toggleFfxivMcp() =
  ## Toggle ffxiv-mcp.service on high-steel with immediate pending feedback.
  if isFfxivMcpRunning():
    echo "FFXIV MCP: stopping"
    markFfxivMcpPending(ptStopping)
    launchDetached("systemctl --user stop " & FfxivMcpServiceName)
  else:
    echo "FFXIV MCP: starting"
    markFfxivMcpPending(ptStarting)
    launchDetached("systemctl --user start " & FfxivMcpServiceName)

proc runHotkeyAction(action: JsonNode) =
  ## Emit a configured uinput hotkey sequence with optional active-window guard.
  var chords: seq[string]
  for item in action{"keys"}.getElems():
    chords.add(item.getStr())
  let
    delayMs = action{"delayMs"}.getInt(DefaultSequenceDelayMs)
    windowClass = action{"window"}.getStr()
  sendKeySequence(chords, delayMs = delayMs, windowClass = windowClass)

proc executeButtonAction*(action: JsonNode) =
  ## Execute an already-resolved button action without consulting the current menu.
  case action{"kind"}.getStr()
  of "none": discard
  of "command":
    let cmd = action["command"].getStr()
    if cmd.startsWith(RachaDesktopCmdPrefix):
      writeRachaDesktopCmd(cmd[RachaDesktopCmdPrefix.len .. ^1])
    else:
      launchDetached(cmd)
  of "grok": launchDetached(GrokCommand)
  of "claude": launchDetached(ClaudeCommand)
  of "ffxiv": launchFfxiv()
  of "microphones": toggleMicMute()
  of "discord": queueDiscordCommand(ToggleDiscordMute)
  of "discordDeafen": queueDiscordCommand(ToggleDiscordDeafen)
  of "openDiscord": openDiscord()
  of "discordAcceptVoice": queueDiscordCall(false)
  of "discordAcceptVideo": queueDiscordCall(true)
  of "hippoCieldalaes": requestCieldalaes()
  of "switchyardFastAbsorb": requestFastAbsorb()
  of "afterDark": requestAfterDark()
  of "hippoTurbo": toggleHippoTurbo()
  of "comfyRachaHighSteel":
    toggleHighSteelComfy("comfyRachaHighSteel", RachaComfyContainer,
      "/home/monofuel/.local/bin/racha-comfyui-start",
      "/home/monofuel/.local/bin/racha-comfyui-stop", "Racha ComfyUI (HS)")
  of "comfyRachaAzem":
    toggleAzemComfy("comfyRachaAzem", RachaComfyContainer, RachaComfyPort,
      "~/bin/racha-comfyui-start", "~/bin/racha-comfyui-stop", "Racha ComfyUI (Azem)")
  of "comfyMonofuelHighSteel":
    toggleHighSteelComfy("comfyMonofuelHighSteel", MonofuelComfyContainer,
      "/home/monofuel/.local/bin/comfyui-start",
      "/home/monofuel/.local/bin/comfyui-stop", "Monofuel ComfyUI (HS)")
  of "comfyMonofuelAzem":
    toggleAzemComfy("comfyMonofuelAzem", MonofuelComfyContainer, MonofuelComfyPort,
      "~/bin/comfyui-start", "~/bin/comfyui-stop", "Monofuel ComfyUI (Azem)")
  of "rachaDesktop":
    toggleRachaDesktop()
  of "rachaGarden":
    toggleRachaGarden()
  of "steamVr":
    toggleSteamVr()
  of "ffxivMcp":
    toggleFfxivMcp()
  of "hotkey":
    runHotkeyAction(action)
  of "mixerOverlay":
    if mixerOverlayStatus(){"visible"}.getBool(): activateMixerOverlay()
  of "obs": discard queueObsOperation(action["operation"].getStr())
  else: raise newException(ValueError, "Unresolved or invalid button action.")

proc pressButton(note: int) =
  ## Run the action bound to a button, if any.
  case buttonBinding(note).action
  of OpenGrok:
    echo fmt"Button 12: {GrokCommand}"
    launchDetached(GrokCommand)
  of OpenClaude:
    echo fmt"Button 9: {ClaudeCommand}"
    launchDetached(ClaudeCommand)
  of LaunchFfxiv:
    launchFfxiv()
  of ToggleMicrophones:
    try:
      toggleMicMute()
    except OSError as error:
      echo "Microphone mute failed: " & error.msg
  of ToggleDiscord:
    try:
      queueDiscordCommand(ToggleDiscordMute)
    except DiscordQueueError as error:
      echo "Button 8: " & error.msg
  of Unassigned:
    discard

proc finalFaderValues*(events: seq[MidiEvent]): OrderedTable[int, int] =
  ## Reduce a batch of events to the newest value per fader, so a burst of
  ## movement applies the final position instead of replaying the sweep.
  for event in events:
    if event.kind == ControlChange:
      result[event.controller] = event.value

proc handleBatch*(dispatcher: Dispatcher, events: seq[MidiEvent]) =
  ## Dispatch a batch of parsed MIDI events, coalescing fader moves.
  for event in events:
    if event.kind == NoteOn:
      pressButton(event.note)
  for controller, value in finalFaderValues(events):
    dispatcher.applyFader(controller, value)

proc handleEvent*(dispatcher: Dispatcher, event: MidiEvent) =
  ## Dispatch one parsed MIDI event to its bound action.
  dispatcher.handleBatch(@[event])
