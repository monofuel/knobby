import
  std/[json, strutils, tables, unittest],
  knobby/[button_config, games_menu, minecraft_menu]

proc fixture(): JsonNode =
  ## Build a Games-installed configuration for testing the Minecraft submenu upgrade.
  let
    home = %*{"key": 1, "title": "Home", "action": {"kind": "menu", "menu": "root", "target": "deck"}}
    toggle = %*{"key": 5, "title": "Menu", "action": {"kind": "deckMenu", "menu": "deck-navigation"}}
  var art = initTable[string, string]()
  for name in GamesArtwork:
    art[name] = "assets/" & name.replace("/", "-") & ".png"
  let base = %*{"version": 1, "root": "root", "menus": [
    {"id": "root", "title": "Home", "mixer": [], "deck": [{"key": 1, "action": {"kind": "none"}}]},
    {"id": "obs", "title": "OBS", "mixer": [], "deck": [home, toggle]},
    {"id": "deck-navigation", "title": "Menu", "mixer": [], "deck": [home, toggle]}
  ]}
  installGamesMenu(base, art)

proc mcArtwork(): Table[string, string] =
  ## Return deterministic managed paths for every Minecraft submenu icon.
  for name in MinecraftMenuArtwork:
    result[name] = "assets/" & name.replace("/", "-") & ".png"

suite "Minecraft Prism submenu":
  test "upgrades Games key 7 to Minecraft submenu with all Prism Launcher instances and VR toggle":
    let
      before = fixture()
      after = installMinecraftMenu(before, mcArtwork())
    validateButtonConfig(after)
    check buttonAt(after, GamesMenuId, "deck", MinecraftGamesKey)["action"] ==
      %*{"kind": "menu", "menu": MinecraftMenuId, "target": "deck"}
    check buttonAt(after, MinecraftMenuId, "deck", 1)["action"] ==
      %*{"kind": "menu", "menu": "root", "target": "deck"}
    check buttonAt(after, MinecraftMenuId, "deck", 5)["action"]["kind"].getStr() == "deckMenu"
    check buttonAt(after, MinecraftMenuId, "deck", 14)["action"]["kind"].getStr() == "steamVr"
    check buttonAt(after, MinecraftMenuId, "deck", 15)["action"]["kind"].getStr() == "back"

    let vrBtn = buttonAt(after, MinecraftMenuId, "deck", 2)
    check vrBtn["title"].getStr() == "Wayfolk VR"
    check "\"vrEnabled\": \"true\"" in vrBtn["action"]["command"].getStr()
    check "--launch wayfolk" in vrBtn["action"]["command"].getStr()

    let flatBtn = buttonAt(after, MinecraftMenuId, "deck", 3)
    check flatBtn["title"].getStr() == "Wayfolk Flat"
    check "\"vrEnabled\": \"false\"" in flatBtn["action"]["command"].getStr()

    let devBtn = buttonAt(after, MinecraftMenuId, "deck", 4)
    check "WAYFOLK_DEV=1" in devBtn["action"]["command"].getStr()

    check "--launch wayfolk-fabric-26.4" in buttonAt(after, MinecraftMenuId, "deck", 6)["action"]["command"].getStr()
    check "--launch wayfolk-vanilla" in buttonAt(after, MinecraftMenuId, "deck", 7)["action"]["command"].getStr()
    check "--launch monopack-2026" in buttonAt(after, MinecraftMenuId, "deck", 8)["action"]["command"].getStr()
    check "--launch work-1.21.8" in buttonAt(after, MinecraftMenuId, "deck", 9)["action"]["command"].getStr()
    check buttonAt(after, MinecraftMenuId, "deck", 10)["action"]["command"].getStr() == prismOpenCommand()

  test "is idempotent and refuses to clobber a custom Games key 7":
    let after = installMinecraftMenu(fixture(), mcArtwork())
    check installMinecraftMenu(after, mcArtwork()) == after
    let custom = fixture()
    for button in custom["menus"]:
      if button["id"].getStr() == GamesMenuId:
        for entry in button["deck"]:
          if entry["key"].getInt() == MinecraftGamesKey:
            entry["action"] = %*{"kind": "command", "command": "custom-game"}
    expect ValueError:
      discard installMinecraftMenu(custom, mcArtwork())
