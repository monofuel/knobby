## Unit tests for FFXIV submenu hierarchy, uinput hotkey parsing, and FFXIV MCP status toggle.

import
  std/[json, strutils, tables, unittest],
  knobby/[button_config, controls_state, ffxiv_menu, uinput_keys]

proc sampleArtwork(): Table[string, string] =
  ## Build dummy managed asset paths for every FFXIV menu artwork key.
  result = initTable[string, string]()
  for name in ffxivArtworkNames():
    result[name] = "assets/" & name.replace("/", "-") & ".png"

proc baseConfig(): JsonNode =
  ## Build a minimal valid Home1/Menu5 config with Games key 2 set to direct FFXIV launch.
  %*{"version": 1, "root": "root", "menus": [
    {"id": "root", "title": "Home", "mixer": [], "deck": []},
    {"id": "deck-navigation", "title": "Nav", "mixer": [], "deck": [
      {"key": 1, "title": "Home", "action": {"kind": "menu", "menu": "root", "target": "deck"},
        "visual": {"showTitle": true}},
      {"key": 5, "title": "Menu", "action": {"kind": "deckMenu", "menu": "deck-navigation"},
        "visual": {"showTitle": true}}
    ]},
    {"id": "obs", "title": "OBS", "mixer": [], "deck": [
      {"key": 5, "title": "Menu", "action": {"kind": "deckMenu", "menu": "deck-navigation"},
        "visual": {"showTitle": true}}
    ]},
    {"id": "games", "title": "Games", "mixer": [], "deck": [
      {"key": 1, "title": "Home", "action": {"kind": "menu", "menu": "root", "target": "deck"},
        "visual": {"showTitle": true}},
      {"key": 2, "title": "FFXIV", "action": {"kind": "ffxiv"},
        "visual": {"showTitle": true}},
      {"key": 5, "title": "Menu", "action": {"kind": "deckMenu", "menu": "deck-navigation"},
        "visual": {"showTitle": true}}
    ]}
  ]}

suite "FFXIV submenu hierarchy":
  test "uinput chord parser and active window class matcher handle valid and invalid inputs":
    let chord = parseChord("Ctrl+Alt+Shift+A")
    check chord.modifiers.len == 3
    check chord.key == 30'u16
    check parseChord("Ctrl+Alt+Shift+1").key == 2'u16
    expect ValueError:
      discard parseChord("Ctrl+F13")
    expect ValueError:
      discard parseChord("Hyper+A")
    expect ValueError:
      discard parseChord("")
    check parseActiveWindowId("_NET_ACTIVE_WINDOW(WINDOW): window id # 0x7600003\n") == "0x7600003"
    check parseActiveWindowId("_NET_ACTIVE_WINDOW(WINDOW): window id # 0x0\n") == ""
    check windowMatchesClass("WM_CLASS(STRING) = \"ffxiv_dx11.exe\", \"ffxiv_dx11.exe\"\n", "ffxiv_dx11.exe")
    check not windowMatchesClass("WM_CLASS(STRING) = \"firefox\", \"firefox\"\n", "ffxiv_dx11.exe")

  test "ffxivMcp control status maps ready, pending, off, and stale states accurately":
    let onObs = FfxivMcpObservation(observed: true, running: true, observedMs: 1000, updatedMs: 1000)
    let startObs = FfxivMcpObservation(
      observed: true, running: false, pending: ptStarting, pendingUntilMs: 5000, observedMs: 1000, updatedMs: 1000)
    let stopObs = FfxivMcpObservation(
      observed: true, running: true, pending: ptStopping, pendingUntilMs: 5000, observedMs: 1000, updatedMs: 1000)
    let offObs = FfxivMcpObservation(observed: true, running: false, observedMs: 1000, updatedMs: 1000)
    let onControls = controlStatusJson(MicObservation(), DiscordObservation(), 1500, ffxivMcp = onObs)
    let startControls = controlStatusJson(MicObservation(), DiscordObservation(), 1500, ffxivMcp = startObs)
    let stopControls = controlStatusJson(MicObservation(), DiscordObservation(), 1500, ffxivMcp = stopObs)
    let offControls = controlStatusJson(MicObservation(), DiscordObservation(), 1500, ffxivMcp = offObs)
    let staleControls = controlStatusJson(MicObservation(), DiscordObservation(), 20_000, ffxivMcp = onObs)
    check controlVisualState("ffxivMcp", onControls) == "ready"
    check controlVisualState("ffxivMcp", startControls) == "running"
    check "starting" in controlStatusDescription("ffxivMcp", startControls)
    check controlVisualState("ffxivMcp", stopControls) == "running"
    check "stopping" in controlStatusDescription("ffxivMcp", stopControls)
    check controlVisualState("ffxivMcp", offControls) == ""
    check controlVisualState("ffxivMcp", staleControls) == "unavailable"

  test "upgrades Games key 2 to FFXIV submenu with single-chord utilities, HUDs, and job submenus":
    let art = sampleArtwork()
    let updated = installFfxivMenu(baseConfig(), art, homeDir = "/home/tester")

    check buttonAt(updated, "games", "deck", FfxivGamesKey)["action"] ==
      %*{"kind": "menu", "menu": FfxivMenuId, "target": "deck"}

    check buttonAt(updated, FfxivMenuId, "deck", 2)["action"] == %*{"kind": "ffxiv"}
    check buttonAt(updated, FfxivMenuId, "deck", 3)["action"]["menu"].getStr() == FfxivJobsMenuId
    check buttonAt(updated, FfxivMenuId, "deck", 15)["action"] ==
      %*{"kind": "command", "command": "xdg-open " & FfxivDashBaseUrl}
    for id in FfxivAllMenuIds:
      if id == FfxivMenuId: continue
      let link = buttonAt(updated, id, "deck", 15)
      check link["action"] == %*{"kind": "menu", "menu": FfxivMenuId, "target": "deck"}
      check link["visual"]["image"].getStr() == art["ffxiv/menu"]
    check buttonAt(updated, FfxivMenuId, "deck", 4)["action"]["menu"].getStr() == FfxivMoreMenuId
    check buttonAt(updated, FfxivHudsMenuId, "deck", 2)["action"] ==
      %*{"kind": "hotkey", "keys": ["Ctrl+Alt+Shift+1"], "window": FfxivWindowClass}
    check buttonAt(updated, FfxivHudsMenuId, "deck", 6)["action"] ==
      %*{"kind": "hotkey", "keys": ["Ctrl+Alt+Shift+4"], "window": FfxivWindowClass}
    check buttonAt(updated, FfxivMoreMenuId, "deck", 13)["action"]["menu"].getStr() == FfxivLinksMenuId
    check buttonAt(updated, FfxivMoreMenuId, "deck", 14)["action"]["menu"].getStr() == FfxivToolsMenuId

    # Verify strictly 1-to-1 role submenu open + single Bar 8 slot chords.
    let healerMenuBtn = buttonAt(updated, FfxivJobsMenuId, "deck", 2)
    check healerMenuBtn["action"] == %*{
      "kind": "menu",
      "menu": FfxivHealerMenuId,
      "target": "deck",
      "keys": [HealerMenuChord],
      "window": FfxivWindowClass
    }
    let crafterMenuBtn = buttonAt(updated, FfxivJobsMenuId, "deck", 6)
    check crafterMenuBtn["action"]["keys"] == %*[CrafterMenuChord]

    let sageBtn = buttonAt(updated, FfxivHealerMenuId, "deck", 2)
    check sageBtn["action"] == %*{
      "kind": "hotkey",
      "keys": [Bar8SlotChords[0]],
      "window": FfxivWindowClass
    }
    let minerBtn = buttonAt(updated, FfxivCrafterMenuId, "deck", 11)
    check minerBtn["action"]["keys"] == %*[Bar8SlotChords[8]]
    let bluBtn = buttonAt(updated, FfxivRangedMenuId, "deck", 10)
    check bluBtn["action"]["keys"] == %*[Bar8SlotChords[11]]

    # Every FFXIV button with keys must obey the 1-press -> 1-command rule.
    for menu in updated["menus"]:
      if menu["id"].getStr().startsWith("ffxiv"):
        for btn in menu["deck"]:
          if btn["action"].hasKey("keys"):
            check btn["action"]["keys"].len == 1
            check btn["action"]["window"].getStr() == FfxivWindowClass
            check not btn["action"].hasKey("delayMs")

    check buttonAt(updated, FfxivToolsMenuId, "deck", 2)["action"] == %*{"kind": "none"}
    check buttonAt(updated, FfxivToolsMenuId, "deck", 3)["action"]["command"].getStr() ==
      "xdg-open /home/tester/.xlcore/ffxivConfig"
    check buttonAt(updated, FfxivToolsMenuId, "deck", 4)["action"]["command"].getStr() ==
      "xdg-open /home/tester/.xlcore/logs"

  test "all 16 utilities match verified chords and remain inert until the game binds them":
    let
      art = sampleArtwork()
      pending = installFfxivMenu(baseConfig(), art, bindingsReady = false)
      active = installFfxivMenu(pending, art)
      pages = [FfxivMenuId, FfxivLogsMenuId, FfxivMoreMenuId]
      suffixes = ["90MNOVRU", "PQSTX", "WYZ"]
    for index, page in pages:
      var found = ""
      for key in 1..15:
        let button = buttonAt(active, page, "deck", key)
        if button["action"]["kind"].getStr() == "hotkey":
          let chord = button["action"]["keys"][0].getStr()
          check chord.startsWith(UtilityPrefix)
          found.add(chord[^1])
          check buttonAt(pending, page, "deck", key)["action"]["kind"].getStr() == "none"
      check found == suffixes[index]
    check installFfxivMenu(active, art) == active
    for menu in active["menus"]:
      for button in menu["deck"]:
        check button["action"]["kind"].getStr() != "ffxivMcp"
    check buttonAt(active, FfxivMenuId, "deck", 12)["action"]["menu"].getStr() == FfxivLogsMenuId
    check buttonAt(active, FfxivMoreMenuId, "deck", 2)["action"]["menu"].getStr() == FfxivHudsMenuId

  test "is idempotent, upgrades legacy v1 FFXIV menu, and refuses to clobber custom Games key 2":
    let art = sampleArtwork()
    let updated = installFfxivMenu(baseConfig(), art, homeDir = "/home/tester")
    check installFfxivMenu(updated, art, homeDir = "/home/tester") == updated

    # Simulate v1 FFXIV menu (missing ffxiv-jobs and having separate restart command in ffxiv-tools).
    var v1 = parseJson($updated)
    var kept = newJArray()
    for menu in v1["menus"]:
      if menu["id"].getStr() notin [FfxivJobsMenuId, FfxivHealerMenuId, FfxivMeleeMenuId,
          FfxivRangedMenuId, FfxivCrafterMenuId]:
        if menu["id"].getStr() == FfxivMenuId:
          menu["deck"] = %*[
            {"key": 1, "title": "Home", "action": {"kind": "menu", "menu": "root", "target": "deck"}},
            {"key": 2, "title": "Start FFXIV", "action": {"kind": "ffxiv"}},
            {"key": 5, "title": "Menu", "action": {"kind": "deckMenu", "menu": "deck-navigation"}}
          ]
        elif menu["id"].getStr() == FfxivToolsMenuId:
          menu["deck"] = %*[
            {"key": 1, "title": "Home", "action": {"kind": "menu", "menu": "root", "target": "deck"}},
            {"key": 2, "title": "Restart MCP", "action": {"kind": "command", "command": "systemctl --user restart ffxiv-mcp.service"}},
            {"key": 5, "title": "Menu", "action": {"kind": "deckMenu", "menu": "deck-navigation"}}
          ]
        kept.add(menu)
    v1["menus"] = kept
    let upgraded = installFfxivMenu(v1, art, homeDir = "/home/tester")
    check buttonAt(upgraded, FfxivToolsMenuId, "deck", 2)["action"] == %*{"kind": "none"}
    check buttonAt(upgraded, FfxivMenuId, "deck", 3)["action"]["menu"].getStr() == FfxivJobsMenuId

    var occupied = baseConfig()
    for menu in occupied["menus"]:
      if menu["id"].getStr() == "games":
        menu["deck"][1]["action"] = %*{"kind": "command", "command": "echo custom"}
    expect ValueError:
      discard installFfxivMenu(occupied, art)
