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

  HudFrameArt = [
    ".OOOOOOOOOOOO.",
    "ODCCCCCCCCCCDO",
    "ODDDDDDDDDDDDO",
    "ODWWODDDDDWWDO",
    "ODDDDDDDDDDDDO",
    "ODDDDDDDDDDDDO",
    "ODDDDDDDDDDDDO",
    "ODGGGGGGGGGGDO",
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

  HatchetArt = [
    "....OOOOO...",
    "...OGGWWGO..",
    "...OGGWWGO..",
    "...OGGGGO...",
    "....OBBO....",
    "....OBBO....",
    "...OBBO.....",
    "..OBBO......",
    ".OBBO.......",
    "OBBO........",
    ".OO........."
  ]

  FishingArt = [
    "........OOO.",
    ".......OBBBO",
    "......OBBO.O",
    ".....OBBO..C",
    "....OBBO...C",
    "...OBBO....C",
    "..OBBO...OCC",
    ".OBBO...OCWC",
    "OBBO.....OCC",
    ".OO.......OO"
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

  ServerArt = [
    ".OOOOOOOOOO.",
    "ODGGGGGGGGDO",
    "ODWWGGGGCCDO",
    "ODDDDDDDDDDO",
    "ODGGGGGGGGDO",
    "ODWWGGGGCCDO",
    "ODDDDDDDDDDO",
    "ODGGGGGGGGDO",
    "ODWWGGGGCCDO",
    ".OOOOOOOOOO."
  ]

  HealerCrossArt = [
    "....OOOO....",
    "....OLLO....",
    "....OWWO....",
    ".OOOOCCOOOO.",
    ".OLLWWWWCCO.",
    ".OCCWWWWCCO.",
    ".OOOOCCOOOO.",
    "....OCCO....",
    "....ODDO....",
    "....OOOO...."
  ]

  NoulithArt = [
    ".OO......OO.",
    "OCWO.OO.OWCO",
    "OCWOOCWOOWCO",
    "OCCOOCWOOCCO",
    ".OO.OCCO.OO.",
    "....OCCO....",
    "....ODDO....",
    ".....OO....."
  ]

  StaffArt = [
    ".....OOOO...",
    "....OYWWYO..",
    "....OYCCYO..",
    ".....OYYO...",
    ".....OBBO...",
    "....OBBO....",
    "...OBBO.....",
    "..OBBO......",
    ".OBBO.......",
    "..OO........"
  ]

  BookArt = [
    ".OOOOOOOOOO.",
    "ODCCWWWWWWCO",
    "ODCCWCCCCWCO",
    "ODCCWWWWWWCO",
    "ODCCWCCCCWCO",
    "ODCCWWWWWWCO",
    "ODCCWWWWWWCO",
    "ODCCCCCCCCCO",
    ".OOOOOOOOOO."
  ]

  ShieldArt = [
    ".OOOOOOOOOO.",
    "OCCWWWWWWCCO",
    "OCWCCCCCCWCO",
    "OCWCWWWWCWCO",
    "OCWCWWWWCWCO",
    ".OCWCCCCWCO.",
    "..OCWCCWCO..",
    "...OCWWCO...",
    "....OCCO....",
    ".....OO....."
  ]

  SwordArt = [
    ".........OO.",
    "........OWCO",
    ".......OWCO.",
    "......OWCO..",
    ".....OWCO...",
    "..OOOWCO....",
    "...OYYO.....",
    "..OBBOO.....",
    ".OBBO.......",
    "..OO........"
  ]

  AxeArt = [
    "....OOOOO...",
    "...OCWWWCO..",
    "..OCCWWCCCO.",
    "..OCCOBBCCO.",
    "...OOOBBO...",
    ".....OBBO...",
    "....OBBO....",
    "...OBBO.....",
    "..OBBO......",
    "...OO......."
  ]

  BowArt = [
    "....OOOO....",
    "..OOBBBBO...",
    ".OBBO..OWO..",
    "OBBO...OWO..",
    "OBBOOWWWWWW.",
    "OBBO...OWO..",
    ".OBBO..OWO..",
    "..OOBBBBO...",
    "....OOOO...."
  ]

  HammerArt = [
    "..OOOOOOOO..",
    ".OGGWWWWGGO.",
    ".OGGGGGGGGO.",
    "..OOOBBOOO..",
    "....OBBO....",
    "....OBBO....",
    "....OBBO....",
    "....OBBO....",
    "....OBBO....",
    "....OOOO...."
  ]

  FlaskArt = [
    "....OOOO....",
    "....OWWO....",
    "....OCCO....",
    "...OCWWCO...",
    "..OCWWWWCO..",
    ".OCCCCCCCCO.",
    "OCCWWWWWWCCO",
    "OCCCCCCCCCCO",
    ".OOOOOOOOOO."
  ]

  MaskArt = [
    "..OOOOOOOO..",
    ".OCCWWWWCCO.",
    "OCWOOCCOOCCO",
    "OCCOCCCCOCCO",
    "OCCCCCCCCCCO",
    ".OCCWWWWCCO.",
    "..OCCCCCCOO.",
    "....OOOO...."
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

type
  ToggleStyle = object
    suffix: string
    theme: ButtonTheme
    tag: string
    ledCol: uint32
    dim: bool
    slash: bool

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

proc renderMcpToggleIcons(dir: string) =
  ## Render the four live-status faces for the FFXIV MCP service toggle button.
  const Styles = [
    ToggleStyle(suffix: "", theme: ThemeSlate, tag: "OFF", ledCol: 0x6b7280, dim: true, slash: false),
    ToggleStyle(suffix: "-ready", theme: ThemeGreen, tag: "ON", ledCol: 0x4ade80, dim: false, slash: false),
    ToggleStyle(suffix: "-running", theme: ThemeAmber, tag: "WAIT", ledCol: 0xfacc15, dim: false, slash: false),
    ToggleStyle(suffix: "-unavailable", theme: ThemeSlate, tag: "ERR", ledCol: 0xef4444, dim: true, slash: true)
  ]
  for style in Styles:
    let pal = {
      'O': OutlineCol,
      'G': if style.dim: rgb(0x636873) else: rgb(0x9ea8b8),
      'W': if style.dim: rgb(0x8c929e) else: rgb(0xeef2f7),
      'D': rgb(0x2d323b),
      'C': rgb(style.ledCol)
    }.toTable()
    var canvas = newButtonCanvas(style.theme)
    canvas.drawSprite(ServerArt, pal, scale = 3, centerY = 23, centerX = 36)
    if style.slash:
      canvas.drawSlash(16, 8, 56, 38, rgb(0xef4444), thickness = 3)
    canvas.drawLabel(style.theme, "MCP", style.tag)
    canvas.saveButtonPng(dir / ("mcp" & style.suffix & ".png"))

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
  renderIcon(dir / "jobs-menu.png", ThemeMenu, SwordArt, menuPal, "JOBS")
  renderIcon(dir / "jobs-healer.png", ThemeMenu, HealerCrossArt, greenPal, "HEALER")
  renderIcon(dir / "jobs-melee.png", ThemeMenu, ShieldArt, crystalPal, "TANK", "MELEE")
  renderIcon(dir / "jobs-ranged.png", ThemeMenu, BowArt, redPal, "RANGED", "MAGIC")
  renderIcon(dir / "jobs-crafter.png", ThemeMenu, HammerArt, amberPal, "CRAFT", "GATHER")
  renderIcon(dir / "dash-menu.png", ThemeMenu, DashGridArt, slatePal, "DASH", "TABS")
  renderIcon(dir / "links-menu.png", ThemeMenu, GlobeArt, menuPal, "FFXIV", "LINKS")
  renderIcon(dir / "tools-menu.png", ThemeMenu, WrenchArt, slatePal, "FFXIV", "TOOLS")

  # Core FFXIV actions and HUD layouts.
  renderIcon(dir / "start.png", ThemeGreen, PlayCrystalArt, greenPal, "START", "FFXIV")
  renderIcon(dir / "dashboard.png", ThemeCyan, DashGridArt, slatePal, "FFXIV", "DASH")
  renderIcon(dir / "hud-1.png", ThemeCyan, HudFrameArt, slatePal, "HUD 1")
  renderIcon(dir / "hud-2.png", ThemeCyan, HudFrameArt, slatePal, "HUD 2")
  renderIcon(dir / "hud-3.png", ThemeCyan, HudFrameArt, slatePal, "HUD 3")
  renderIcon(dir / "hud-4.png", ThemeCyan, HudFrameArt, slatePal, "HUD 4")

  # Live-status FFXIV MCP toggle faces.
  renderMcpToggleIcons(dir)

  # Healer jobs (green).
  renderIcon(dir / "job-sge.png", ThemeGreen, NoulithArt, greenPal, "SGE")
  renderIcon(dir / "job-whm.png", ThemeGreen, StaffArt, greenPal, "WHM")
  renderIcon(dir / "job-sch.png", ThemeGreen, BookArt, greenPal, "SCH")
  renderIcon(dir / "job-ast.png", ThemeGreen, StarArt, greenPal, "AST")

  # Tank jobs (blue/cyan).
  renderIcon(dir / "job-pld.png", ThemeCyan, ShieldArt, crystalPal, "PLD")
  renderIcon(dir / "job-war.png", ThemeCyan, AxeArt, crystalPal, "WAR")
  renderIcon(dir / "job-drk.png", ThemeCyan, SwordArt, crystalPal, "DRK")
  renderIcon(dir / "job-gnb.png", ThemeCyan, SwordArt, crystalPal, "GNB")

  # Melee DPS jobs (red).
  renderIcon(dir / "job-drg.png", ThemeRed, SwordArt, redPal, "DRG")
  renderIcon(dir / "job-mnk.png", ThemeRed, StarArt, redPal, "MNK")
  renderIcon(dir / "job-nin.png", ThemeRed, SwordArt, redPal, "NIN")
  renderIcon(dir / "job-sam.png", ThemeRed, SwordArt, redPal, "SAM")
  renderIcon(dir / "job-rpr.png", ThemeRed, AxeArt, redPal, "RPR")
  renderIcon(dir / "job-vpr.png", ThemeRed, SwordArt, redPal, "VPR")

  # Ranged, Magic, and Limited jobs.
  renderIcon(dir / "job-brd.png", ThemeRed, BowArt, redPal, "BRD")
  renderIcon(dir / "job-mch.png", ThemeRed, WrenchArt, redPal, "MCH")
  renderIcon(dir / "job-dnc.png", ThemeRed, StarArt, redPal, "DNC")
  renderIcon(dir / "job-blm.png", ThemeRed, StaffArt, redPal, "BLM")
  renderIcon(dir / "job-smn.png", ThemeRed, BookArt, redPal, "SMN")
  renderIcon(dir / "job-rdm.png", ThemeRed, SwordArt, redPal, "RDM")
  renderIcon(dir / "job-pct.png", ThemeRed, StaffArt, redPal, "PCT")
  renderIcon(dir / "job-blu.png", ThemeCyan, MaskArt, crystalPal, "BLU")
  renderIcon(dir / "job-bst.png", ThemeAmber, AxeArt, amberPal, "BST")

  # Crafter (DoH, amber) and Gatherer (DoL, green) jobs.
  renderIcon(dir / "job-crp.png", ThemeAmber, HatchetArt, amberPal, "CRP")
  renderIcon(dir / "job-bsm.png", ThemeAmber, HammerArt, amberPal, "BSM")
  renderIcon(dir / "job-wvr.png", ThemeAmber, StaffArt, amberPal, "WVR")
  renderIcon(dir / "job-arm.png", ThemeAmber, ShieldArt, amberPal, "ARM")
  renderIcon(dir / "job-gsm.png", ThemeAmber, CrystalArt, amberPal, "GSM")
  renderIcon(dir / "job-ltw.png", ThemeAmber, BagArt, amberPal, "LTW")
  renderIcon(dir / "job-alc.png", ThemeAmber, FlaskArt, amberPal, "ALC")
  renderIcon(dir / "job-cul.png", ThemeAmber, TrophyArt, amberPal, "CUL")
  renderIcon(dir / "job-min.png", ThemeGreen, PickaxeArt, slatePal, "MIN")
  renderIcon(dir / "job-btn.png", ThemeGreen, HatchetArt, slatePal, "BTN")
  renderIcon(dir / "job-fsh.png", ThemeGreen, FishingArt, crystalPal, "FSH")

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
  renderIcon(dir / "teamcraft.png", ThemeCyan, WrenchArt, crystalPal, "TEAM", "CRAFT")
  renderIcon(dir / "wiki.png", ThemeSlate, QuestArt, slatePal, "FFXIV", "WIKI")
  renderIcon(dir / "lodestone.png", ThemeCyan, CrystalArt, crystalPal, "LODE", "STONE")
  renderIcon(dir / "eorzea-db.png", ThemeAmber, GlobeArt, amberPal, "EORZEA", "DB")

  # Local tool shortcuts.
  renderIcon(dir / "config-dir.png", ThemeAmber, FolderArt, amberPal, "CONFIG", "DIR")
  renderIcon(dir / "logs-dir.png", ThemeSlate, FolderArt, slatePal, "LOGS", "DIR")

  echo "Generated 72x72 pixel-art FFXIV Stream Deck icons in " & dir

when isMainModule:
  main()
