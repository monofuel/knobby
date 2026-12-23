import
  std/[json, os, unittest],
  knobby/[button_config, button_runtime, status]

proc tempPaths(name: string): ButtonPaths =
  ## Create an isolated temporary button config directory for one test case.
  let root = getTempDir() / ("knobby-virtual-input-" & name & "-" & $getCurrentProcessId())
  removeDir(root)
  createDir(root)
  ButtonPaths(configDir: root / "config", stateDir: root / "state")

suite "virtual input routing":
  test "virtual Deck keys work without a physical Stream Deck attached":
    let paths = tempPaths("deck")
    defer: removeDir(paths.configDir.parentDir())

    var config = defaultButtonConfig()
    var subMenu = copy(config["menus"][0])
    subMenu["id"] = %"sub"
    subMenu["title"] = %"Sub"
    for entry in subMenu["deck"]:
      if entry["key"].getInt() == 1:
        entry["title"] = %"Back"
        entry["action"] = %*{"kind": "back"}
      elif entry["key"].getInt() == 2:
        entry["title"] = %"Say Hi"
        entry["action"] = %*{"kind": "command", "command": "echo hi"}
    config["menus"].add(subMenu)
    for entry in config["menus"][0]["deck"]:
      if entry["key"].getInt() == 3:
        entry["action"] = %*{"kind": "menu", "menu": "sub", "target": "deck"}
      elif entry["key"].getInt() == 4:
        entry["action"] = %*{"kind": "command", "command": "echo root"}

    createDir(paths.configDir)
    writeFile(paths.configPath(), encodeConfigFile(config))
    initializeButtons(paths)
    resetDeckInput()

    let statusBefore = buttonRuntimeStatus()
    check not statusBefore["deckReady"].getBool()
    check statusBefore["deckMenu"].getStr() == "root"

    let navReply = triggerVirtualDeckKey(3)
    check navReply["ok"].getBool()
    check navReply["deckMenu"].getStr() == "sub"

    let actionReply = triggerVirtualDeckKey(2)
    check actionReply["ok"].getBool()
    let actions = takeButtonActions()
    check actions.len == 1
    check actions[0]["device"].getStr() == "deck"
    check actions[0]["key"].getInt() == 2
    check actions[0]["action"]["command"].getStr() == "echo hi"

    let backReply = triggerVirtualDeckKey(1)
    check backReply["ok"].getBool()
    check backReply["deckMenu"].getStr() == "root"

    expect(ValueError):
      discard triggerVirtualDeckKey(0)
    expect(ValueError):
      discard triggerVirtualDeckKey(16)

  test "virtual mixer buttons dispatch actions and record flash timestamps without stuck held":
    let paths = tempPaths("mixer")
    defer: removeDir(paths.configDir.parentDir())

    initializeState("test-virtual-mixer")
    initializeButtons(paths)

    let reply = triggerVirtualMixerButton(12)
    check reply["ok"].getBool()
    check reply["mixerMenu"].getStr() == "root"
    let actions = takeButtonActions()
    check actions.len == 1
    check actions[0]["device"].getStr() == "mixer"
    check actions[0]["key"].getInt() == 12

    flashMixerButton(12)
    flashDeckKey(4)
    let snap = readKnobbyState()
    check not snap.mixer.held[11]
    check snap.mixer.lastPressMs[11] > 0
    check not snap.deckHeld[4]
    check snap.deckPressedMs[4] > 0

    expect(ValueError):
      discard triggerVirtualMixerButton(0)
    expect(ValueError):
      discard triggerVirtualMixerButton(13)
