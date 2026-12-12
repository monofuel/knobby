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
  test "installs Monolab on Home key 9 with four ComfyUI toggles and Turbo shortcut":
    let installed = installMonolabMenu(sampleBaseConfig(), sampleArtwork())
    let rootEntry = buttonAt(installed, "root", "deck", MonolabRootKey)
    check rootEntry["action"] == %*{"kind": "menu", "menu": MonolabMenuId, "target": "deck"}
    check buttonAt(installed, MonolabMenuId, "deck", 2)["action"]["kind"].getStr() == "comfyRachaHighSteel"
    check buttonAt(installed, MonolabMenuId, "deck", 3)["action"]["kind"].getStr() == "comfyRachaAzem"
    check buttonAt(installed, MonolabMenuId, "deck", 6)["action"]["kind"].getStr() == "hippoTurbo"
    check buttonAt(installed, MonolabMenuId, "deck", 7)["action"]["kind"].getStr() == "comfyMonofuelHighSteel"
    check buttonAt(installed, MonolabMenuId, "deck", 8)["action"]["kind"].getStr() == "comfyMonofuelAzem"
    check buttonAt(installed, MonolabMenuId, "deck", 15)["action"]["kind"].getStr() == "back"
    # Idempotent re-run preserves existing config.
    check installMonolabMenu(installed, sampleArtwork()) == installed
