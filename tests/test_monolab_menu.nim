import
  std/[json, os, tables, unittest],
  knobby/[button_config, monolab_menu]

proc sampleBaseConfig(): JsonNode =
  %*{
    "version": 1,
    "root": "root",
    "menus": [
      {
        "id": "root",
        "title": "Main",
        "mixer": [],
        "deck": [
          {"key": 1, "title": "Home", "action": {"kind": "none"}},
          {"key": 8, "title": "Hippo Turbo", "customLogic": true, "action": {"kind": "hippoTurbo"},
            "visual": {"image": "assets/turbo.png", "showTitle": false}}
        ]
      },
      {
        "id": "obs",
        "title": "OBS",
        "mixer": [],
        "deck": [
          {"key": 1, "title": "Home", "action": {"kind": "menu", "menu": "root", "target": "deck"}},
          {"key": 5, "title": "Menu", "action": {"kind": "deckMenu", "menu": "deck-navigation"}}
        ]
      },
      {
        "id": "deck-navigation",
        "title": "Menu",
        "mixer": [],
        "deck": [
          {"key": 1, "title": "Home", "action": {"kind": "menu", "menu": "root", "target": "deck"}},
          {"key": 5, "title": "Menu", "action": {"kind": "deckMenu", "menu": "deck-navigation"}}
        ]
      }
    ]
  }

proc sampleArtwork(): Table[string, string] =
  result = initTable[string, string]()
  for name in monolabArtworkNames():
    result[name] = "assets/" & name.extractFilename() & ".png"

suite "monolab menu installation":
  test "installs Monolab with Cieldalaes below Turbo and preserves existing keys":
    let installed = installMonolabMenu(sampleBaseConfig(), sampleArtwork())
    let rootEntry = buttonAt(installed, "root", "deck", MonolabRootKey)
    check rootEntry["action"] == %*{"kind": "menu", "menu": MonolabMenuId, "target": "deck"}
    check buttonAt(installed, MonolabMenuId, "deck", 2)["action"]["kind"].getStr() == "comfyRachaHighSteel"
    check buttonAt(installed, MonolabMenuId, "deck", 3)["action"]["kind"].getStr() == "comfyRachaAzem"
    check buttonAt(installed, MonolabMenuId, "deck", 6)["action"]["kind"].getStr() == "hippoTurbo"
    check buttonAt(installed, MonolabMenuId, "deck", 7)["action"]["kind"].getStr() == "comfyMonofuelHighSteel"
    check buttonAt(installed, MonolabMenuId, "deck", 8)["action"]["kind"].getStr() == "comfyMonofuelAzem"
    check buttonAt(installed, MonolabMenuId, "deck", 12)["action"]["kind"].getStr() == "switchyardFastAbsorb"
    check buttonAt(installed, MonolabMenuId, "deck", 13)["action"]["kind"].getStr() == "afterDark"
    check buttonAt(installed, MonolabMenuId, "deck", 15)["action"]["kind"].getStr() == "none"
    # Idempotent re-run preserves existing config.
    check installMonolabMenu(installed, sampleArtwork()) == installed
    # The additive migration preserves existing shortcuts and refreshes only requested art.
    var legacy = parseJson($installed)
    for menu in legacy["menus"]:
      if menu["id"].getStr() == MonolabMenuId:
        var i = 0
        while i < menu["deck"].len:
          if menu["deck"][i]["key"].getInt() in [11, 12, 13]:
            menu["deck"].elems.delete(i)
          else:
            inc i
        menu["deck"].add(%*{"key": 15, "title": "Back", "action": {"kind": "back"}})
    var updatedArt = sampleArtwork()
    updatedArt["monolab/menu"] = "assets/new-monolab-menu.png"
    let refreshed = installMonolabMenu(legacy, updatedArt, refreshArtwork = true)
    check buttonAt(refreshed, MonolabMenuId, "deck", 15)["action"]["kind"].getStr() == "back"
    let ciel = buttonAt(refreshed, MonolabMenuId, "deck", 11)
    check ciel["action"]["kind"].getStr() == "hippoCieldalaes"
    check ciel["visual"]["states"].len == 3
    check ciel["customLogic"].getBool()
    let absorb = buttonAt(refreshed, MonolabMenuId, "deck", 12)
    check absorb["action"]["kind"].getStr() == "switchyardFastAbsorb"
    check absorb["visual"]["states"].len == 4
    check absorb["visual"]["states"].hasKey("paused")
    check absorb["customLogic"].getBool()
    let ad = buttonAt(refreshed, MonolabMenuId, "deck", 13)
    check ad["action"]["kind"].getStr() == "afterDark"
    check ad["visual"]["states"].len == 3
    check ad["customLogic"].getBool()
    check buttonAt(refreshed, "root", "deck", MonolabRootKey)["visual"]["image"].getStr() ==
      "assets/new-monolab-menu.png"
