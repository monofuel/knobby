## Generate 72x72 Knobby-styled pixel-art Stream Deck PNGs for the FFXIV submenus.

import
  std/[os, tables],
  ./pixel_button

const
  CrystalArt = [
    ".....OO.....",
    "....OCCO....",
    "...OCWWCO...",
    "..OCWLLWCO..",
    ".OCWLLLLWCO.",
    "OCWLLCCLLWCO",
    "OCWCCCCCCWCO",
    ".OCDDDDDDCO.",
    "..OCDDDDCO..",
    "...OCDDCO...",
    "....OCCO....",
    ".....OO....."
  ]

  PlayCrystalArt = [
    "....OOOO....",
    "...OCWWCO...",
    "..OCWGGWCO..",
    ".OCWGPPGWCO.",
    "OCWGPPPPGWCO",
    "OCWGPPPGPWCO",
    "OCWGPPPPGWCO",
    ".OCWGPPGWCO.",
    "..OCWGGWCO..",
    "...OCDDCO...",
    "....OOOO...."
  ]

  DashGridArt = [
    ".OOOOOOOOOOOO.",
    "ODBBBBBBBBBBDO",
    "ODWWWWWWWWWWDO",
    "ODBBBBBBBBBBDO",
    "ODGGGGODCCCCDO",
    "ODGGGGODCCCCDO",
    "ODDDDDODDDDDDO",
    "ODAAAAODGGGGDO",
    "ODAAAAODGGGGDO",
    "ODDDDDDDDDDDDO",
    ".OOOOOOOOOOOO."
  ]

  QuestArt = [
    "....OOOO....",
    "...OYYYYO...",
    "..OYWWWWYO..",
    "..OYWWWWYO..",
    "...OYWWYO...",
    "...OYYYYO...",
    "....OYYO....",
    "....OOOO....",
    "............",
    "....OOOO....",
    "...OYWWYO...",
    "....OOOO...."
  ]

  PickaxeArt = [
    "....OOOOOO..",
    "..OOGGGWWGO.",
    ".OGWWGGGGWGO",
    ".OGG..OO..OO",
    "..OO.OBBO...",
    "....OBBO....",
    "...OBBO.....",
    "..OBBO......",
    ".OBBO.......",
    "OBBO........",
    ".OO........."
  ]

  IslandArt = [
    "....OOOO....",
    "..OOGGGGOO..",
    ".OGGLGGLGGO.",
    "..OOOBBOOO..",
    "....OBBO....",
    "....OBBO....",
    "...OOBBOO...",
    "..OYYYYYYO..",
    ".OYYYYYYYYO.",
    "OCCCCCCCCCCO",
    ".OOOOOOOOOO."
  ]

  BagArt = [
    "....OOOO....",
    "...OBBBBO...",
    "..OOBYYBOO..",
    ".OBBBBBBBBO.",
    "OBBBYYYYBBBO",
    "OBBBBBBBBBBO",
    "OBBBDDDDDBBO",
    "OBBDDDDDDBBO",
    ".OBBBBBBBBO.",
    "..OOOOOOOO.."
  ]

  CoinsArt = [
    "....OOOO....",
    "..OOYYYYOO..",
    ".OYYWWWWYYO.",
    ".OYWWYYWWYO.",
    ".OYYYYYYYYO.",
    "..OOYYYYOO..",
    ".OYYWWWWYYO.",
    "OYYWYYYYWYYO",
    "OYYYYYYYYYYO",
    ".OOOOOOOOOO."
  ]

  TrophyArt = [
    ".OOOOOOOOOO.",
    "OYYWWWWWWYYO",
    "OYOYYYYYYOYO",
    "OYOYYYYYYOYO",
    ".OOYYYYYYOO.",
    "...OYYYYO...",
    "....OYYO....",
    "...OYYYYO...",
    "..OYYYYYYO..",
    "..OOOOOOOO.."
  ]

  StarArt = [
    ".....OO.....",
    "....OYYO....",
    "....OYWO....",
    "OOOOYWWYOOOO",
    "OYYWWWWWWYYO",
    ".OYYWWWWYYO.",
    "..OYYYYYYO..",
    ".OYYYOOYYYO.",
    ".OYOO..OOYO.",
    ".OO......OO."
  ]

  KeyboardArt = [
    ".OOOOOOOOOOOO.",
    "ODGGGGGGGGGGDO",
    "ODWWOWWOWWOWDO",
    "ODGGGGGGGGGGDO",
    "ODWOWWOWWOWWDO",
    "ODGGGGGGGGGGDO",
    "ODWWOWWWWWWWDO",
    "ODDDDDDDDDDDDO",
    ".OOOOOOOOOOOO."
  ]

  MoonArt = [
    "....OOOOO...",
    "..OOCCWWCO..",
    ".OCWWCCOOO..",
    "OCWWCO......",
    "OCWCO.......",
    "OCWCO.......",
    "OCWWCO......",
    ".OCWWCCOOO..",
    "..OOCCWWCO..",
    "....OOOOO..."
  ]

  PlanetArt = [
    "........OO..",
    "....OOOO..O.",
    "..OOBBBBOO..",
    ".OBBWWBBBOO.",
    "OBBWWBBBBBOO",
    "OOBBBBBBBBOO",
    ".OOBBBBBBBO.",
    "..OOBBBBOO..",
    ".O..OOOO....",
    "..OO........"
  ]

  GlobeArt = [
    "...OOOOOO...",
    "..OCWWCCCO..",
    ".OCWWCCCCCO.",
    "OCWCCOOCCWCO",
    "OCCCCWWCCCCO",
    "OCWCCOOCCWCO",
    ".OCCCCWCCCO.",
    "..OCCCWCCO..",
    "...OOOOOO..."
  ]

  WrenchArt = [
    ".......OOOO.",
    "......OGGWGO",
    ".....OGG..GO",
    ".....OGGGGO.",
    "....OGGGGO..",
    "...OGGGO....",
    "..OGGGO.....",
    ".OGGGO......",
    "OGGGO.......",
    ".OOO........"
  ]

  FolderArt = [
    ".OOOOO......",
    "OYYYYYOOOOO.",
    "OYWWWWWWWWYO",
    "OYYYYYYYYYYO",
    "OYYYYYYYYYYO",
    "OYYDDDDDDYYO",
    "OYYYYYYYYYYO",
    ".OOOOOOOOOO."
  ]

  StopArt = [
    ".OOOOOOOOOO.",
    "ORRRRRRRRRRO",
    "ORWWWWWWWWRO",
    "ORWDDDDDDWRO",
    "ORWDDDDDDWRO",
    "ORWDDDDDDWRO",
    "ORWDDDDDDWRO",
    "ORWWWWWWWWRO",
    "ORRRRRRRRRRO",
    ".OOOOOOOOOO."
  ]

  ThemeCyan = ButtonTheme(
    border: rgb(0x2878a8),
    hi: rgb(0x58a8d8),
    lo: rgb(0x0c446a),
    divider: rgb(0x082e4a),
    text: rgb(0xa8e0ff),
    shadow: rgb(0x0c2e48),
    dimTop: false
  )

proc crystalPalette(mainCol, hiCol, darkCol: uint32): Table[char, Rgb] =
  ## Build a crystal/icon palette with consistent outline and highlights.
  {
    'O': OutlineCol,
    'C': rgb(mainCol),
    'L': rgb(hiCol),
    'W': rgb(0xffffff),
    'D': rgb(darkCol),
    'G': rgb(0x4ade80),
    'P': rgb(0xffffff),
    'B': rgb(0x8b5a2b),
    'Y': rgb(0xfacc15),
    'A': rgb(0xf59e0b),
    'R': rgb(0xef4444)
  }.toTable()

proc renderIcon(path: string, theme: ButtonTheme, art: openArray[string],
    pal: Table[char, Rgb], line1: string, line2 = "", scale = 3) =
  ## Render one 72x72 pixel-art button PNG and save it to disk.
  var canvas = newButtonCanvas(theme)
  canvas.drawSprite(art, pal, scale = scale, centerY = 23, centerX = 36)
  canvas.drawLabel(theme, line1, line2)
  canvas.saveButtonPng(path)

proc main() =
  ## Generate all 72x72 FFXIV submenu icons into assets/ffxiv/.
  let dir = currentSourcePath().parentDir().parentDir() / "assets" / "ffxiv"
  createDir(dir)

  let
    crystalPal = crystalPalette(0x38bdf8, 0x93c5fd, 0x1d4ed8)
    menuPal = crystalPalette(0xc084fc, 0xe9d5ff, 0x6b21a8)
    greenPal = crystalPalette(0x22c55e, 0x86efac, 0x15803d)
    amberPal = crystalPalette(0xf59e0b, 0xfde68a, 0xb45309)
    redPal = crystalPalette(0xef4444, 0xfca5a5, 0x991b1b)
    slatePal = {
      'O': OutlineCol,
      'G': rgb(0xa8b0bc),
      'W': rgb(0xeef2f7),
      'D': rgb(0x383d46),
      'B': rgb(0x8b5a2b),
      'C': rgb(0x38bdf8),
      'A': rgb(0xf59e0b),
      'Y': rgb(0xfacc15),
      'R': rgb(0xef4444)
    }.toTable()
    planetPal = {
      'O': OutlineCol,
      'B': rgb(0x60a5fa),
      'W': rgb(0xe0f2fe)
    }.toTable()

  # Submenu navigation tiles (purple ThemeMenu).
  renderIcon(dir / "menu.png", ThemeMenu, CrystalArt, menuPal, "FFXIV", "MENU")
  renderIcon(dir / "dash-menu.png", ThemeMenu, DashGridArt, slatePal, "DASH", "TABS")
  renderIcon(dir / "links-menu.png", ThemeMenu, GlobeArt, menuPal, "FFXIV", "LINKS")
  renderIcon(dir / "tools-menu.png", ThemeMenu, WrenchArt, slatePal, "FFXIV", "TOOLS")

  # Core FFXIV actions.
  renderIcon(dir / "start.png", ThemeGreen, PlayCrystalArt, greenPal, "START", "FFXIV")
  renderIcon(dir / "dashboard.png", ThemeCyan, DashGridArt, slatePal, "FFXIV", "DASH")

  # Dashboard tab shortcuts.
  renderIcon(dir / "overview.png", ThemeCyan, DashGridArt, slatePal, "OVER", "VIEW")
  renderIcon(dir / "quests.png", ThemeAmber, QuestArt, amberPal, "QUESTS")
  renderIcon(dir / "gathering.png", ThemeGreen, PickaxeArt, slatePal, "GATHER")
  renderIcon(dir / "inventory.png", ThemeSlate, BagArt, amberPal, "BAGS")
  renderIcon(dir / "market.png", ThemeAmber, CoinsArt, amberPal, "MARKET")
  renderIcon(dir / "island.png", ThemeGreen, IslandArt, crystalPal, "ISLAND")
  renderIcon(dir / "achievements.png", ThemeAmber, TrophyArt, amberPal, "ACHIEVE")
  renderIcon(dir / "goldsaucer.png", ThemeAmber, StarArt, amberPal, "GOLD", "SAUCER")
  renderIcon(dir / "keybound.png", ThemeCyan, KeyboardArt, slatePal, "KEY", "BOUND")
  renderIcon(dir / "occult.png", ThemeMenu, MoonArt, menuPal, "OCCULT")
  renderIcon(dir / "cosmic.png", ThemeCyan, PlanetArt, planetPal, "COSMIC")

  # Web links.
  renderIcon(dir / "universalis.png", ThemeAmber, CoinsArt, amberPal, "UNIV", "MARKET")
  renderIcon(dir / "garland.png", ThemeGreen, GlobeArt, greenPal, "GARLAND")
  renderIcon(dir / "teamcraft.png", ThemeCyan, WrenchArt, slatePal, "TEAM", "CRAFT")
  renderIcon(dir / "wiki.png", ThemeSlate, GlobeArt, crystalPal, "FFXIV", "WIKI")
  renderIcon(dir / "lodestone.png", ThemeCyan, CrystalArt, crystalPal, "LODE", "STONE")
  renderIcon(dir / "eorzea-db.png", ThemeSlate, DashGridArt, slatePal, "EORZEA", "DB")

  # Local tools & MCP service controls.
  renderIcon(dir / "mcp-restart.png", ThemeAmber, WrenchArt, slatePal, "RESTART", "MCP")
  renderIcon(dir / "mcp-start.png", ThemeGreen, PlayCrystalArt, greenPal, "START", "MCP")
  renderIcon(dir / "mcp-stop.png", ThemeRed, StopArt, redPal, "STOP", "MCP")
  renderIcon(dir / "config-dir.png", ThemeSlate, FolderArt, amberPal, "CONFIG", "DIR")
  renderIcon(dir / "logs-dir.png", ThemeSlate, FolderArt, slatePal, "LOGS", "DIR")

  echo "Generated 72x72 pixel-art FFXIV Stream Deck icons in " & dir

when isMainModule:
  main()
