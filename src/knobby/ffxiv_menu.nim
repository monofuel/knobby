## Stream Deck FFXIV navigation and single-chord hotbar bindings.

import
  std/[json, strutils, tables],
  ./button_config

const
  FfxivGamesMenuId* = "games"
  FfxivGamesKey* = 2
  FfxivMenuId* = "ffxiv"
  FfxivHudsMenuId* = "ffxiv-huds"
  FfxivLogsMenuId* = "ffxiv-logs"
  FfxivMoreMenuId* = "ffxiv-more"
  FfxivJobsMenuId* = "ffxiv-jobs"
  FfxivHealerMenuId* = "ffxiv-jobs-healer"
  FfxivMeleeMenuId* = "ffxiv-jobs-melee"
  FfxivRangedMenuId* = "ffxiv-jobs-ranged"
  FfxivCrafterMenuId* = "ffxiv-jobs-crafter"
  FfxivDashMenuId* = "ffxiv-dash"
  FfxivLinksMenuId* = "ffxiv-links"
  FfxivToolsMenuId* = "ffxiv-tools"

  FfxivAllMenuIds* = [
    FfxivMenuId, FfxivJobsMenuId, FfxivHudsMenuId, FfxivLogsMenuId, FfxivMoreMenuId,
    FfxivHealerMenuId, FfxivMeleeMenuId, FfxivRangedMenuId, FfxivCrafterMenuId,
    FfxivDashMenuId, FfxivLinksMenuId, FfxivToolsMenuId
  ]

  FfxivWindowClass* = "ffxiv_dx11.exe"
  FfxivDashBaseUrl* = "http://localhost:4242/"
  UtilityPrefix* = "Ctrl+Alt+Shift+"
  MainUtilities* = [
    (key: 6, title: "Teleport", suffix: "9", art: "ffxiv/teleport"),
    (key: 7, title: "Return", suffix: "0", art: "ffxiv/return"),
    (key: 8, title: "Alpaca", suffix: "M", art: "ffxiv/alpaca"),
    (key: 9, title: "Repair", suffix: "N", art: "ffxiv/repair"),
    (key: 10, title: "Saddlebag", suffix: "O", art: "ffxiv/saddlebag"),
    (key: 11, title: "Camera Mode", suffix: "V", art: "ffxiv/camera"),
    (key: 13, title: "Timers", suffix: "R", art: "ffxiv/timers"),
    (key: 14, title: "Emotes", suffix: "U", art: "ffxiv/emotes")
  ]
  LogUtilities* = [
    (key: 2, title: "Crafting Log", suffix: "P", art: "ffxiv/crafting-log"),
    (key: 3, title: "Gathering Log", suffix: "Q", art: "ffxiv/gathering-log"),
    (key: 4, title: "Challenge Log", suffix: "S", art: "ffxiv/challenge-log"),
    (key: 6, title: "Wondrous Tails", suffix: "T", art: "ffxiv/tails"),
    (key: 7, title: "Currency", suffix: "X", art: "ffxiv/currency")
  ]
  MoreUtilities* = [
    (key: 6, title: "Sprint", suffix: "W", art: "ffxiv/sprint"),
    (key: 7, title: "Maelstrom Ticket", suffix: "Y", art: "ffxiv/ticket"),
    (key: 8, title: "Change Pose", suffix: "Z", art: "ffxiv/pose")
  ]

  HudLayoutChords* = [
    "Ctrl+Alt+Shift+1",
    "Ctrl+Alt+Shift+2",
    "Ctrl+Alt+Shift+3",
    "Ctrl+Alt+Shift+4"
  ]

  HealerMenuChord* = "Ctrl+Alt+Shift+5"
  CrafterMenuChord* = "Ctrl+Alt+Shift+6"
  MeleeMenuChord* = "Ctrl+Alt+Shift+7"
  RangedMenuChord* = "Ctrl+Alt+Shift+8"

  Bar8SlotChords* = [
    "Ctrl+Alt+Shift+A", # Slot 1
    "Ctrl+Alt+Shift+B", # Slot 2
    "Ctrl+Alt+Shift+C", # Slot 3
    "Ctrl+Alt+Shift+D", # Slot 4
    "Ctrl+Alt+Shift+E", # Slot 5
    "Ctrl+Alt+Shift+F", # Slot 6
    "Ctrl+Alt+Shift+G", # Slot 7
    "Ctrl+Alt+Shift+H", # Slot 8
    "Ctrl+Alt+Shift+I", # Slot 9
    "Ctrl+Alt+Shift+J", # Slot 10
    "Ctrl+Alt+Shift+K", # Slot 11
    "Ctrl+Alt+Shift+L"  # Slot 12
  ]

  FfxivDashTabs* = [
    (key: 2, title: "Overview", hash: "overview", art: "ffxiv/overview"),
    (key: 3, title: "Quests", hash: "quests", art: "ffxiv/quests"),
    (key: 4, title: "Gathering", hash: "gathering", art: "ffxiv/gathering"),
    (key: 6, title: "Inventory", hash: "inventory", art: "ffxiv/inventory"),
    (key: 7, title: "Market", hash: "market", art: "ffxiv/market"),
    (key: 8, title: "Island", hash: "island", art: "ffxiv/island"),
    (key: 9, title: "Achievements", hash: "achievements", art: "ffxiv/achievements"),
    (key: 10, title: "Gold Saucer", hash: "goldsaucer", art: "ffxiv/goldsaucer"),
    (key: 11, title: "Keybound", hash: "keybound", art: "ffxiv/keybound"),
    (key: 12, title: "Occult", hash: "occult", art: "ffxiv/occult"),
    (key: 13, title: "Cosmic", hash: "cosmic", art: "ffxiv/cosmic")
  ]

  FfxivWebLinks* = [
    (key: 2, title: "Universalis", url: "https://universalis.app/", art: "ffxiv/universalis"),
    (key: 3, title: "Garland", url: "https://www.garlandtools.org/db/", art: "ffxiv/garland"),
    (key: 4, title: "Teamcraft", url: "https://ffxivteamcraft.com/", art: "ffxiv/teamcraft"),
    (key: 6, title: "FFXIV Wiki", url: "https://ffxiv.consolegameswiki.com/wiki/FF14_Wiki", art: "ffxiv/wiki"),
    (key: 7, title: "Lodestone", url: "https://na.finalfantasyxiv.com/lodestone/", art: "ffxiv/lodestone"),
    (key: 8, title: "Eorzea DB", url: "https://na.finalfantasyxiv.com/lodestone/playguide/db/", art: "ffxiv/eorzea-db")
  ]

  FfxivHealerJobs* = [
    (key: 2, title: "Sage", slot: 1, art: "ffxiv/job-sge"),
    (key: 3, title: "White Mage", slot: 2, art: "ffxiv/job-whm"),
    (key: 4, title: "Scholar", slot: 3, art: "ffxiv/job-sch"),
    (key: 6, title: "Astrologian", slot: 4, art: "ffxiv/job-ast")
  ]

  FfxivMeleeJobs* = [
    (key: 2, title: "Paladin", slot: 1, art: "ffxiv/job-pld"),
    (key: 3, title: "Warrior", slot: 2, art: "ffxiv/job-war"),
    (key: 4, title: "Dark Knight", slot: 3, art: "ffxiv/job-drk"),
    (key: 6, title: "Gunbreaker", slot: 4, art: "ffxiv/job-gnb"),
    (key: 7, title: "Dragoon", slot: 5, art: "ffxiv/job-drg"),
    (key: 8, title: "Monk", slot: 6, art: "ffxiv/job-mnk"),
    (key: 9, title: "Ninja", slot: 7, art: "ffxiv/job-nin"),
    (key: 10, title: "Samurai", slot: 8, art: "ffxiv/job-sam"),
    (key: 11, title: "Reaper", slot: 9, art: "ffxiv/job-rpr"),
    (key: 12, title: "Viper", slot: 10, art: "ffxiv/job-vpr")
  ]

  FfxivRangedJobs* = [
    (key: 2, title: "Bard", slot: 1, art: "ffxiv/job-brd"),
    (key: 3, title: "Machinist", slot: 2, art: "ffxiv/job-mch"),
    (key: 4, title: "Dancer", slot: 3, art: "ffxiv/job-dnc"),
    (key: 6, title: "Black Mage", slot: 4, art: "ffxiv/job-blm"),
    (key: 7, title: "Summoner", slot: 5, art: "ffxiv/job-smn"),
    (key: 8, title: "Red Mage", slot: 6, art: "ffxiv/job-rdm"),
    (key: 9, title: "Pictomancer", slot: 7, art: "ffxiv/job-pct"),
    (key: 10, title: "Blue Mage", slot: 12, art: "ffxiv/job-blu"),
    (key: 11, title: "Beastmaster", slot: 11, art: "ffxiv/job-bst")
  ]

  FfxivCrafterJobs* = [
    (key: 2, title: "Carpenter", slot: 1, art: "ffxiv/job-crp"),
    (key: 3, title: "Blacksmith", slot: 2, art: "ffxiv/job-bsm"),
    (key: 4, title: "Weaver", slot: 3, art: "ffxiv/job-wvr"),
    (key: 6, title: "Armorer", slot: 4, art: "ffxiv/job-arm"),
    (key: 7, title: "Goldsmith", slot: 5, art: "ffxiv/job-gsm"),
    (key: 8, title: "Leatherworker", slot: 6, art: "ffxiv/job-ltw"),
    (key: 9, title: "Alchemist", slot: 7, art: "ffxiv/job-alc"),
    (key: 10, title: "Culinarian", slot: 8, art: "ffxiv/job-cul"),
    (key: 11, title: "Miner", slot: 9, art: "ffxiv/job-min"),
    (key: 12, title: "Botanist", slot: 10, art: "ffxiv/job-btn"),
    (key: 13, title: "Fisher", slot: 11, art: "ffxiv/job-fsh")
  ]

  FfxivStaticArtwork* = [
    "ffxiv/menu", "ffxiv/start", "ffxiv/dashboard",
    "ffxiv/jobs-menu", "ffxiv/jobs-healer", "ffxiv/jobs-melee", "ffxiv/jobs-ranged", "ffxiv/jobs-crafter",
    "ffxiv/dash-menu", "ffxiv/links-menu", "ffxiv/tools-menu",
    "ffxiv/huds-menu", "ffxiv/logs-menu", "ffxiv/more-menu",
    "ffxiv/hud-1", "ffxiv/hud-2", "ffxiv/hud-3", "ffxiv/hud-4",
    "ffxiv/job-sge", "ffxiv/job-whm", "ffxiv/job-sch", "ffxiv/job-ast",
    "ffxiv/job-pld", "ffxiv/job-war", "ffxiv/job-drk", "ffxiv/job-gnb",
    "ffxiv/job-drg", "ffxiv/job-mnk", "ffxiv/job-nin", "ffxiv/job-sam", "ffxiv/job-rpr", "ffxiv/job-vpr",
    "ffxiv/job-brd", "ffxiv/job-mch", "ffxiv/job-dnc", "ffxiv/job-blm", "ffxiv/job-smn", "ffxiv/job-rdm",
    "ffxiv/job-pct", "ffxiv/job-blu", "ffxiv/job-bst",
    "ffxiv/job-crp", "ffxiv/job-bsm", "ffxiv/job-wvr", "ffxiv/job-arm", "ffxiv/job-gsm", "ffxiv/job-ltw",
    "ffxiv/job-alc", "ffxiv/job-cul", "ffxiv/job-min", "ffxiv/job-btn", "ffxiv/job-fsh",
    "ffxiv/overview", "ffxiv/quests", "ffxiv/gathering", "ffxiv/inventory",
    "ffxiv/market", "ffxiv/island", "ffxiv/achievements", "ffxiv/goldsaucer",
    "ffxiv/keybound", "ffxiv/occult", "ffxiv/cosmic",
    "ffxiv/universalis", "ffxiv/garland", "ffxiv/teamcraft", "ffxiv/wiki",
    "ffxiv/lodestone", "ffxiv/eorzea-db",
    "ffxiv/config-dir", "ffxiv/logs-dir"
  ]

proc ffxivArtworkNames*(): seq[string] =
  ## List every artwork asset name required by the FFXIV Stream Deck menu hierarchy.
  for name in FfxivStaticArtwork:
    result.add(name)
  for button in MainUtilities: result.add(button.art)
  for button in LogUtilities: result.add(button.art)
  for button in MoreUtilities: result.add(button.art)

proc ffxivDashTabCommand*(hash: string): string =
  ## Build the xdg-open command that opens the FFXIV dashboard directly to a specific tab.
  "xdg-open '" & FfxivDashBaseUrl & "#" & hash & "'"

proc staticFace(key: int, title: string, action: JsonNode, image: string): JsonNode =
  ## Construct a static Stream Deck button face with pixel-art artwork.
  %*{"key": key, "title": title, "action": action,
    "visual": {"image": image, "showTitle": false}}

proc addUtilities(deck: JsonNode, buttons: openArray[tuple[key: int, title, suffix, art: string]],
    artwork: Table[string, string], bindingsReady: bool) =
  ## Keep new slots inert during the game-side keybind migration.
  for button in buttons:
    let action = if bindingsReady:
      %*{"kind": "hotkey", "keys": [UtilityPrefix & button.suffix], "window": FfxivWindowClass}
    else:
      %*{"kind": "none"}
    let face = staticFace(button.key, button.title, action, artwork[button.art])
    if not bindingsReady:
      face["title"] = %("Pending " & button.title)
      face["visual"]["showTitle"] = %true
    deck.add(face)

proc hudFace(key, layoutNum: int, artwork: Table[string, string]): JsonNode =
  ## Construct a native FFXIV HUD layout hotkey button guarded by the FFXIV window class.
  staticFace(key, "HUD " & $layoutNum,
    %*{"kind": "hotkey", "keys": [HudLayoutChords[layoutNum - 1]], "window": FfxivWindowClass},
    artwork["ffxiv/hud-" & $layoutNum])

proc jobFace(key: int, title: string, bar8Slot: int, image: string): JsonNode =
  ## Construct a strictly 1-to-1 FFXIV job-switch button firing one shared Bar 8 slot chord.
  staticFace(key, title,
    %*{"kind": "hotkey",
      "keys": [Bar8SlotChords[bar8Slot - 1]],
      "window": FfxivWindowClass},
    image)

proc menuLinkFace(key: int, title, menuId, image: string): JsonNode =
  ## Construct a Deck-only submenu navigation face.
  staticFace(key, title, %*{"kind": "menu", "menu": menuId, "target": "deck"}, image)

proc roleMenuLinkFace(key: int, title, menuId, roleChord, image: string): JsonNode =
  ## Construct a Deck submenu button that also emits one single role-copy chord for FFXIV.
  staticFace(key, title,
    %*{"kind": "menu", "menu": menuId, "target": "deck",
      "keys": [roleChord], "window": FfxivWindowClass},
    image)

proc commandFace(key: int, title, command, image: string): JsonNode =
  ## Construct a shell-command button face.
  staticFace(key, title, %*{"kind": "command", "command": command}, image)

proc ffxivLink(artwork: Table[string, string]): JsonNode =
  ## Return directly to the FFXIV page from any depth without sending a chord.
  menuLinkFace(15, "FFXIV", FfxivMenuId, artwork["ffxiv/menu"])

proc upsertMenu(menus: JsonNode, menuNode: JsonNode) =
  ## Insert a menu or replace an existing FFXIV-owned menu with the same ID.
  let targetId = menuNode["id"].getStr()
  for index, existing in menus.elems:
    if existing{"id"}.getStr() == targetId:
      menus.elems[index] = menuNode
      return
  menus.add(menuNode)

proc findMenu(menus: JsonNode, id: string): JsonNode =
  ## Return the menu with the given ID, or nil when absent.
  for menu in menus:
    if menu{"id"}.getStr() == id:
      return menu
  nil

proc hasMultiStepJobHotkeys(menus: JsonNode): bool =
  ## Detect earlier 2-step job sequences so upgrading migrates them to strictly 1-to-1 chords.
  for id in [FfxivJobsMenuId, FfxivHealerMenuId, FfxivMeleeMenuId, FfxivRangedMenuId, FfxivCrafterMenuId]:
    let menu = findMenu(menus, id)
    if menu.isNil: continue
    for btn in menu{"deck"}.getElems():
      if btn{"action"}{"kind"}.getStr() == "hotkey" and btn{"action"}{"keys"}.len > 1:
        return true
  false

proc buildJobRoleMenu(id, title: string,
    jobs: openArray[tuple[key: int, title: string, slot: int, art: string]],
    home, toggle: JsonNode, artwork: Table[string, string]): JsonNode =
  ## Build a single-page job submenu under Home1/Menu5/FFXIV15 navigation with 1-to-1 Bar 8 chords.
  var deck = newJArray()
  deck.add(parseJson($home))
  deck.add(parseJson($toggle))
  for job in jobs:
    deck.add(jobFace(job.key, job.title, job.slot, artwork[job.art]))
  deck.add(ffxivLink(artwork))
  %*{"id": id, "title": title, "mixer": [], "deck": deck}

proc installFfxivMenu*(source: JsonNode, artwork: Table[string, string],
    homeDir = "/home/monofuel", refresh = false, bindingsReady = true): JsonNode =
  ## Install the utility layout and preserve other workflows and the existing role chords.
  result = parseJson($source)
  let
    games = findMenu(result["menus"], FfxivGamesMenuId)
    existingFfxiv = findMenu(result["menus"], FfxivMenuId)
    existingJobs = findMenu(result["menus"], FfxivJobsMenuId)
  if games.isNil:
    raise newException(ValueError, "Games menu is missing.")

  let
    ffxivMenuAction = %*{"kind": "menu", "menu": FfxivMenuId, "target": "deck"}
    legacyFfxivAction = %*{"kind": "ffxiv"}
  var keySlot = -1
  for index, btn in games["deck"].elems:
    if btn{"key"}.getInt() == FfxivGamesKey:
      keySlot = index
      let act = btn{"action"}
      if act != ffxivMenuAction and act != legacyFfxivAction and act{"kind"}.getStr() != "none":
        raise newException(ValueError, "Games key 2 is occupied by an unrelated action; refusing to replace it.")

  let
    pending = not existingFfxiv.isNil and
      buttonAt(result, FfxivMenuId, "deck", 6)["title"].getStr() == "Pending Teleport"
    needsUpgrade = existingFfxiv.isNil or existingJobs.isNil or
      findMenu(result["menus"], FfxivHudsMenuId).isNil or
      buttonAt(result, FfxivMenuId, "deck", 15)["action"]["kind"].getStr() == "back" or
      hasMultiStepJobHotkeys(result["menus"]) or refresh or (pending and bindingsReady)
  if not needsUpgrade:
    if keySlot < 0 or games["deck"][keySlot]{"action"} != ffxivMenuAction:
      raise newException(ValueError, "An unrelated FFXIV menu already exists.")
    return canonicalButtonConfig(result)

  let
    home = parseJson($buttonAt(result, "deck-navigation", "deck", 1))
    toggle = parseJson($buttonAt(result, "obs", "deck", 5))
  if home["action"] != %*{"kind": "menu", "menu": result["root"], "target": "deck"} or
      toggle["action"]{"kind"}.getStr() != "deckMenu":
    raise newException(ValueError, "FFXIV menu requires the existing Home1/Menu5 navigation.")

  # Main FFXIV submenu.
  var ffxivDeck = newJArray()
  ffxivDeck.add(parseJson($home))
  ffxivDeck.add(staticFace(2, "Start FFXIV", %*{"kind": "ffxiv"}, artwork["ffxiv/start"]))
  ffxivDeck.add(menuLinkFace(3, "Jobs", FfxivJobsMenuId, artwork["ffxiv/jobs-menu"]))
  ffxivDeck.add(menuLinkFace(4, "More", FfxivMoreMenuId, artwork["ffxiv/more-menu"]))
  ffxivDeck.add(parseJson($toggle))
  ffxivDeck.addUtilities(MainUtilities, artwork, bindingsReady)
  ffxivDeck.add(menuLinkFace(12, "Logs", FfxivLogsMenuId, artwork["ffxiv/logs-menu"]))
  ffxivDeck.add(commandFace(15, "Dashboard", "xdg-open " & FfxivDashBaseUrl, artwork["ffxiv/dashboard"]))
  upsertMenu(result["menus"], %*{"id": FfxivMenuId, "title": "FFXIV", "mixer": [], "deck": ffxivDeck})

  let
    logs = %*[home, toggle, ffxivLink(artwork)]
    huds = %*[home, toggle, ffxivLink(artwork)]
    more = %*[home, toggle, ffxivLink(artwork)]
  logs.addUtilities(LogUtilities, artwork, bindingsReady)
  upsertMenu(result["menus"], %*{"id": FfxivLogsMenuId, "title": "FFXIV Logs", "mixer": [], "deck": logs})
  for index, key in [2, 3, 4, 6]:
    huds.add(hudFace(key, index + 1, artwork))
  upsertMenu(result["menus"], %*{"id": FfxivHudsMenuId, "title": "FFXIV HUDs", "mixer": [], "deck": huds})
  more.add(menuLinkFace(2, "HUDs", FfxivHudsMenuId, artwork["ffxiv/huds-menu"]))
  more.add(menuLinkFace(4, "Dash Tabs", FfxivDashMenuId, artwork["ffxiv/dash-menu"]))
  more.addUtilities(MoreUtilities, artwork, bindingsReady)
  more.add(commandFace(9, "Quests", ffxivDashTabCommand("quests"), artwork["ffxiv/quests"]))
  more.add(menuLinkFace(13, "Links", FfxivLinksMenuId, artwork["ffxiv/links-menu"]))
  more.add(menuLinkFace(14, "Tools", FfxivToolsMenuId, artwork["ffxiv/tools-menu"]))
  upsertMenu(result["menus"], %*{"id": FfxivMoreMenuId, "title": "FFXIV More", "mixer": [], "deck": more})

  # Jobs hub submenu: each role button opens its submenu and fires 1 single Bar 9 copy chord.
  var jobsDeck = newJArray()
  jobsDeck.add(parseJson($home))
  jobsDeck.add(roleMenuLinkFace(2, "Healers", FfxivHealerMenuId, HealerMenuChord, artwork["ffxiv/jobs-healer"]))
  jobsDeck.add(roleMenuLinkFace(3, "Tanks & Melee", FfxivMeleeMenuId, MeleeMenuChord, artwork["ffxiv/jobs-melee"]))
  jobsDeck.add(roleMenuLinkFace(4, "Ranged & Magic", FfxivRangedMenuId, RangedMenuChord, artwork["ffxiv/jobs-ranged"]))
  jobsDeck.add(parseJson($toggle))
  jobsDeck.add(roleMenuLinkFace(6, "Craft & Gather", FfxivCrafterMenuId, CrafterMenuChord, artwork["ffxiv/jobs-crafter"]))
  jobsDeck.add(ffxivLink(artwork))
  upsertMenu(result["menus"], %*{"id": FfxivJobsMenuId, "title": "FFXIV Jobs", "mixer": [], "deck": jobsDeck})

  # Four role job submenus firing 1 single Bar 8 slot chord per press.
  upsertMenu(result["menus"], buildJobRoleMenu(
    FfxivHealerMenuId, "FFXIV Healers", FfxivHealerJobs, home, toggle, artwork))
  upsertMenu(result["menus"], buildJobRoleMenu(
    FfxivMeleeMenuId, "FFXIV Tank/Melee", FfxivMeleeJobs, home, toggle, artwork))
  upsertMenu(result["menus"], buildJobRoleMenu(
    FfxivRangedMenuId, "FFXIV Ranged/Magic", FfxivRangedJobs, home, toggle, artwork))
  upsertMenu(result["menus"], buildJobRoleMenu(
    FfxivCrafterMenuId, "FFXIV Craft/Gather", FfxivCrafterJobs, home, toggle, artwork))

  # Dashboard tabs submenu.
  var dashDeck = newJArray()
  dashDeck.add(parseJson($home))
  dashDeck.add(parseJson($toggle))
  for tab in FfxivDashTabs:
    dashDeck.add(commandFace(tab.key, tab.title, ffxivDashTabCommand(tab.hash), artwork[tab.art]))
  dashDeck.add(ffxivLink(artwork))
  upsertMenu(result["menus"], %*{"id": FfxivDashMenuId, "title": "FFXIV Dash", "mixer": [], "deck": dashDeck})

  # Web links submenu.
  var linksDeck = newJArray()
  linksDeck.add(parseJson($home))
  linksDeck.add(parseJson($toggle))
  for link in FfxivWebLinks:
    linksDeck.add(commandFace(link.key, link.title, "xdg-open " & link.url, artwork[link.art]))
  linksDeck.add(ffxivLink(artwork))
  upsertMenu(result["menus"], %*{"id": FfxivLinksMenuId, "title": "FFXIV Links", "mixer": [], "deck": linksDeck})

  # Local directories.
  var toolsDeck = newJArray()
  toolsDeck.add(parseJson($home))
  toolsDeck.add(commandFace(3, "Config Dir", "xdg-open " & homeDir & "/.xlcore/ffxivConfig",
    artwork["ffxiv/config-dir"]))
  toolsDeck.add(commandFace(4, "Logs Dir", "xdg-open " & homeDir & "/.xlcore/logs",
    artwork["ffxiv/logs-dir"]))
  toolsDeck.add(parseJson($toggle))
  toolsDeck.add(ffxivLink(artwork))
  upsertMenu(result["menus"], %*{"id": FfxivToolsMenuId, "title": "FFXIV Tools", "mixer": [], "deck": toolsDeck})

  # Upgrade Games key 2 to open the FFXIV submenu.
  let entry = menuLinkFace(FfxivGamesKey, "FFXIV", FfxivMenuId, artwork["ffxiv/menu"])
  if keySlot < 0:
    games["deck"].add(entry)
  else:
    games["deck"].elems[keySlot] = entry

  result = canonicalButtonConfig(result)
