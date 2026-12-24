import
  std/[json, os, tables],
  ./[button_config, games_menu]

const
  FfxivMenuId* = "ffxiv"
  FfxivDashMenuId* = "ffxiv-dash"
  FfxivLinksMenuId* = "ffxiv-links"
  FfxivToolsMenuId* = "ffxiv-tools"
  FfxivGamesKey* = 2
  FfxivBackKey* = 15
  FfxivDashboardBaseUrl* = "http://localhost:4242/"
  FfxivConfigDir* = "/home/monofuel/.xlcore/ffxivConfig"
  FfxivLogsDir* = "/home/monofuel/.xlcore/logs"
  FfxivMcpService* = "ffxiv-mcp.service"
  FfxivMenuArtwork* = [
    "ffxiv/menu",
    "ffxiv/start",
    "ffxiv/dashboard",
    "ffxiv/dash-menu",
    "ffxiv/links-menu",
    "ffxiv/tools-menu",
    "ffxiv/overview",
    "ffxiv/quests",
    "ffxiv/gathering",
    "ffxiv/inventory",
    "ffxiv/market",
    "ffxiv/island",
    "ffxiv/achievements",
    "ffxiv/goldsaucer",
    "ffxiv/keybound",
    "ffxiv/occult",
    "ffxiv/cosmic",
    "ffxiv/universalis",
    "ffxiv/garland",
    "ffxiv/teamcraft",
    "ffxiv/wiki",
    "ffxiv/lodestone",
    "ffxiv/eorzea-db",
    "ffxiv/mcp-restart",
    "ffxiv/mcp-start",
    "ffxiv/mcp-stop",
    "ffxiv/config-dir",
    "ffxiv/logs-dir"
  ]

type
  FfxivMenuEntry* = tuple[key: int, title: string, action: JsonNode, art: string]

proc openUrlCommand*(url: string): string =
  ## Build an xdg-open shell command for one URL or local directory.
  "xdg-open " & quoteShell(url)

proc ffxivDashboardUrl*(tab = ""): string =
  ## Return the local FFXIV dashboard URL, optionally targeting a specific tab hash.
  if tab.len > 0: FfxivDashboardBaseUrl & "#" & tab
  else: FfxivDashboardBaseUrl

proc ffxivMcpServiceCommand*(operation: string): string =
  ## Build a systemd user control command for the FFXIV MCP service.
  "systemctl --user " & operation & " " & FfxivMcpService

proc ffxivMainEntries*(): seq[FfxivMenuEntry] =
  ## Return the top-level FFXIV submenu entries: launch, dashboard, quick tabs, and nested submenus.
  @[
    (2, "Start FFXIV", %*{"kind": "ffxiv"}, "ffxiv/start"),
    (3, "Dashboard", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl())}, "ffxiv/dashboard"),
    (4, "Dash Tabs", %*{"kind": "menu", "menu": FfxivDashMenuId, "target": "deck"}, "ffxiv/dash-menu"),
    (6, "Links", %*{"kind": "menu", "menu": FfxivLinksMenuId, "target": "deck"}, "ffxiv/links-menu"),
    (7, "Tools", %*{"kind": "menu", "menu": FfxivToolsMenuId, "target": "deck"}, "ffxiv/tools-menu"),
    (8, "Quests", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("quests"))}, "ffxiv/quests"),
    (9, "Gathering", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("gathering"))}, "ffxiv/gathering"),
    (10, "Island", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("island"))}, "ffxiv/island")
  ]

proc ffxivDashEntries*(): seq[FfxivMenuEntry] =
  ## Return direct tab-launch buttons for the nested FFXIV Dashboard submenu.
  @[
    (2, "Overview", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("overview"))}, "ffxiv/overview"),
    (3, "Quests", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("quests"))}, "ffxiv/quests"),
    (4, "Gathering", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("gathering"))}, "ffxiv/gathering"),
    (6, "Inventory", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("inventory"))}, "ffxiv/inventory"),
    (7, "Market", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("market"))}, "ffxiv/market"),
    (8, "Island", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("island"))}, "ffxiv/island"),
    (9, "Achievements", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("achievements"))}, "ffxiv/achievements"),
    (10, "Gold Saucer", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("goldsaucer"))}, "ffxiv/goldsaucer"),
    (11, "Keybound", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("keybound"))}, "ffxiv/keybound"),
    (12, "Occult", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("occult"))}, "ffxiv/occult"),
    (13, "Cosmic", %*{"kind": "command", "command": openUrlCommand(ffxivDashboardUrl("cosmic"))}, "ffxiv/cosmic")
  ]

proc ffxivLinksEntries*(): seq[FfxivMenuEntry] =
  ## Return reference web links for the nested FFXIV Links submenu.
  @[
    (2, "Universalis", %*{"kind": "command", "command": openUrlCommand("https://universalis.app/")}, "ffxiv/universalis"),
    (3, "Garland", %*{"kind": "command", "command": openUrlCommand("https://www.garlandtools.org/db/")}, "ffxiv/garland"),
    (4, "Teamcraft", %*{"kind": "command", "command": openUrlCommand("https://ffxivteamcraft.com/")}, "ffxiv/teamcraft"),
    (6, "FFXIV Wiki", %*{"kind": "command", "command": openUrlCommand("https://ffxiv.consolegameswiki.com/wiki/FF14_Wiki")}, "ffxiv/wiki"),
    (7, "Lodestone", %*{"kind": "command", "command": openUrlCommand("https://na.finalfantasyxiv.com/lodestone/")}, "ffxiv/lodestone"),
    (8, "Eorzea DB", %*{"kind": "command", "command": openUrlCommand("https://na.finalfantasyxiv.com/lodestone/playguide/db/")}, "ffxiv/eorzea-db")
  ]

proc ffxivToolsEntries*(): seq[FfxivMenuEntry] =
  ## Return local service and config folder controls for the nested FFXIV Tools submenu.
  @[
    (2, "Restart MCP", %*{"kind": "command", "command": ffxivMcpServiceCommand("restart")}, "ffxiv/mcp-restart"),
    (3, "Start MCP", %*{"kind": "command", "command": ffxivMcpServiceCommand("start")}, "ffxiv/mcp-start"),
    (4, "Stop MCP", %*{"kind": "command", "command": ffxivMcpServiceCommand("stop")}, "ffxiv/mcp-stop"),
    (6, "Config Dir", %*{"kind": "command", "command": openUrlCommand(FfxivConfigDir)}, "ffxiv/config-dir"),
    (7, "Logs Dir", %*{"kind": "command", "command": openUrlCommand(FfxivLogsDir)}, "ffxiv/logs-dir")
  ]

proc ffxivFace(key: int, title: string, action: JsonNode, image: string): JsonNode =
  ## Build an ordinary editable FFXIV button with labeled pixel-art icon.
  %*{"key": key, "title": title, "action": action,
    "visual": {"image": image, "showTitle": false}}

proc ensureSubmenu(config: JsonNode, id, title: string, entries: seq[FfxivMenuEntry],
    artwork: Table[string, string], home, toggle, back: JsonNode) =
  ## Create or idempotently update one FFXIV submenu while preserving user edits.
  var existing: JsonNode
  for menu in config["menus"]:
    if menu["id"].getStr() == id:
      existing = menu
  if existing.isNil:
    var deck = newJArray()
    deck.add(parseJson($home))
    deck.add(parseJson($toggle))
    for (key, label, action, art) in entries:
      deck.add(ffxivFace(key, label, action, artwork[art]))
    if back["action"]{"kind"}.getStr() == "back":
      deck.add(parseJson($back))
    config["menus"].add(%*{"id": id, "title": title, "mixer": [], "deck": deck})
    return

  for (key, label, action, art) in entries:
    var
      hasAction = false
      keyIndex = -1
    for index, button in existing["deck"].elems:
      if button["action"] == action:
        hasAction = true
      if button["key"].getInt() == key:
        keyIndex = index
    if not hasAction:
      if keyIndex >= 0 and existing["deck"][keyIndex]["action"]{"kind"}.getStr() != "none":
        raise newException(ValueError, title & " key " & $key & " is occupied by a custom button.")
      let btn = ffxivFace(key, label, action, artwork[art])
      if keyIndex >= 0: existing["deck"].elems[keyIndex] = btn
      else: existing["deck"].add(btn)

proc installFfxivMenu*(source: JsonNode, artwork: Table[string, string]): JsonNode =
  ## Upgrade Games key 2 to the FFXIV submenu with Start FFXIV and nested Dashboard/Links/Tools submenus.
  result = parseJson($source)
  var games, existing: JsonNode
  for menu in result["menus"]:
    if menu["id"].getStr() == GamesMenuId: games = menu
    if menu["id"].getStr() == FfxivMenuId: existing = menu
  if games.isNil:
    raise newException(ValueError, "FFXIV menu requires the Games menu.")

  let
    menuAction = %*{"kind": "menu", "menu": FfxivMenuId, "target": "deck"}
    legacyAction = %*{"kind": "ffxiv"}
  var gamesSlot = -1
  for index, button in games["deck"].elems:
    if button["key"].getInt() == FfxivGamesKey:
      gamesSlot = index
      let act = button["action"]
      if act != menuAction and act != legacyAction and act{"kind"}.getStr() != "none":
        raise newException(ValueError, "Games key 2 contains a custom action; refusing to replace it.")

  if not existing.isNil and (gamesSlot < 0 or
      (games["deck"][gamesSlot]["action"] != menuAction and
       games["deck"][gamesSlot]["action"] != legacyAction)):
    raise newException(ValueError, "An unrelated FFXIV menu already exists.")

  let
    home = parseJson($buttonAt(result, "deck-navigation", "deck", 1))
    toggle = parseJson($buttonAt(result, "obs", "deck", 5))
    back = parseJson($buttonAt(result, GamesMenuId, "deck", FfxivBackKey))
  if home["action"] != %*{"kind": "menu", "menu": result["root"], "target": "deck"} or
      toggle["action"]{"kind"}.getStr() != "deckMenu":
    raise newException(ValueError, "FFXIV menu requires Home1/Menu5 navigation.")

  ensureSubmenu(result, FfxivMenuId, "FFXIV", ffxivMainEntries(), artwork, home, toggle, back)
  ensureSubmenu(result, FfxivDashMenuId, "FFXIV Dash", ffxivDashEntries(), artwork, home, toggle, back)
  ensureSubmenu(result, FfxivLinksMenuId, "FFXIV Links", ffxivLinksEntries(), artwork, home, toggle, back)
  ensureSubmenu(result, FfxivToolsMenuId, "FFXIV Tools", ffxivToolsEntries(), artwork, home, toggle, back)

  let entry = ffxivFace(FfxivGamesKey, "FFXIV", menuAction, artwork["ffxiv/menu"])
  if gamesSlot < 0:
    games["deck"].add(entry)
  elif games["deck"][gamesSlot]["action"] != menuAction:
    games["deck"].elems[gamesSlot] = entry

  validateButtonConfig(result)
