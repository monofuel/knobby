import
  std/[json, strutils, tables, unittest],
  knobby/[button_config, ffxiv_menu, games_menu]

proc ffxivFixture(): JsonNode =
  ## Build a Games-installed configuration for testing the FFXIV submenu upgrade.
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

proc ffxivArtwork(): Table[string, string] =
  ## Return deterministic managed paths for every FFXIV submenu icon.
  for name in FfxivMenuArtwork:
    result[name] = "assets/" & name.replace("/", "-") & ".png"

suite "FFXIV submenu hierarchy":
  test "upgrades Games key 2 to FFXIV submenu with Start FFXIV and nested Dash/Links/Tools submenus":
    let
      before = ffxivFixture()
      after = installFfxivMenu(before, ffxivArtwork())
    validateButtonConfig(after)

    check buttonAt(after, GamesMenuId, "deck", FfxivGamesKey)["action"] ==
      %*{"kind": "menu", "menu": FfxivMenuId, "target": "deck"}
    check buttonAt(after, FfxivMenuId, "deck", 1)["action"] ==
      %*{"kind": "menu", "menu": "root", "target": "deck"}
    check buttonAt(after, FfxivMenuId, "deck", 2)["action"] == %*{"kind": "ffxiv"}
    check buttonAt(after, FfxivMenuId, "deck", 4)["action"] ==
      %*{"kind": "menu", "menu": FfxivDashMenuId, "target": "deck"}
    check buttonAt(after, FfxivMenuId, "deck", 5)["action"]["kind"].getStr() == "deckMenu"
    check buttonAt(after, FfxivMenuId, "deck", 6)["action"] ==
      %*{"kind": "menu", "menu": FfxivLinksMenuId, "target": "deck"}
    check buttonAt(after, FfxivMenuId, "deck", 7)["action"] ==
      %*{"kind": "menu", "menu": FfxivToolsMenuId, "target": "deck"}
    check buttonAt(after, FfxivMenuId, "deck", 15)["action"]["kind"].getStr() == "back"

    check "#quests" in buttonAt(after, FfxivDashMenuId, "deck", 3)["action"]["command"].getStr()
    check buttonAt(after, FfxivDashMenuId, "deck", 15)["action"]["kind"].getStr() == "back"
    check "universalis.app" in buttonAt(after, FfxivLinksMenuId, "deck", 2)["action"]["command"].getStr()
    check "restart ffxiv-mcp.service" in
      buttonAt(after, FfxivToolsMenuId, "deck", 2)["action"]["command"].getStr()

  test "is idempotent and refuses to clobber a custom Games key 2":
    let after = installFfxivMenu(ffxivFixture(), ffxivArtwork())
    check installFfxivMenu(after, ffxivArtwork()) == after
    let custom = ffxivFixture()
    for menu in custom["menus"]:
      if menu["id"].getStr() == GamesMenuId:
        for entry in menu["deck"]:
          if entry["key"].getInt() == FfxivGamesKey:
            entry["action"] = %*{"kind": "command", "command": "custom-ffxiv"}
    expect ValueError:
      discard installFfxivMenu(custom, ffxivArtwork())
