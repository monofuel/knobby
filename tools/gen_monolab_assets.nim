## Generate 72x72 Knobby-styled pixel-art Stream Deck PNGs for the Monolab ComfyUI submenu.

import
  std/[os, tables],
  ./pixel_button

const
  LabFlaskArt = [
    ".....OOOOOO.....",
    ".....OLLLLOO....",
    "......OSSO......",
    "......OSSO......",
    ".....OOSSOO.....",
    "....OSSSSSSO....",
    "...OSSSSSSSSO...",
    "..OSSCCCCCCSSO..",
    ".OSCCWWWWCCCCSO.",
    ".OCCCWWCCCCCCCO.",
    "OCCCCCCCWWCCCCCO",
    "OCCCCCCCCCCCCCCO",
    "OCCCMMMMMMCCCCCO",
    ".OMMMMMMMMMMMMO.",
    "..OOOOOOOOOOOO.."
  ]

  MiniRachaBadge = [
    ".OO......OO.",
    "OCLO....OLCO",
    "OCPLO..OLPCO",
    "OCCCCOOCCCCO",
    "OCCCCCCCCCCO",
    "OCCWOCCWOCCO",
    "OCCEOCCEOCCO",
    "OCMMCNNCMMCO",
    ".OCMMMMMMCO.",
    "..OCCCCCCO..",
    "...OOOOOO..."
  ]

  MiniMonoBadge = [
    ".OOOOOOOOOO.",
    "OBBBBBBBBBBO",
    "OBCCBBBBCCBO",
    "OBCWCBBCWCBO",
    "OBCCWBBWCCBO",
    "OBCCWWWWCCBO",
    "OBCCBBBBCCBO",
    "OBCCBBBBCCBO",
    "OBBBBBBBBBBO",
    ".OOOOOOOOOO."
  ]

  PcTowerArt = [
    ".OOOOOOOOO.",
    "ODDDDDDDDDO",
    "ODGGGGGGDDO",
    "ODGLLLLGDDO",
    "ODGGGGGGDDO",
    "ODDDDDDDDDO",
    "ODDDLLLDDDO",
    "ODDLAAALDDO",
    "ODDLAAALDDO",
    "ODDDLLLDDDO",
    "ODDDDDDDDDO",
    "ODGGDDDAADO",
    "ODDDDDDDDDO",
    ".OOOOOOOOO."
  ]

  ServerRackArt = [
    ".OOOOOOOOOO.",
    "ODDDDDDDDDDO",
    "ODWWWWWWAADO",
    "ODGGGGGGGADO",
    "ODDDDDDDDDDO",
    "ODWWWWWWAADO",
    "ODGGGGGGGADO",
    "ODDDDDDDDDDO",
    "ODWWWWWWAADO",
    "ODGGGGGGGADO",
    "ODDDDDDDDDDO",
    ".OOOOOOOOOO."
  ]

type
  ComfyStateStyle = object
    suffix: string
    theme: ButtonTheme
    tag: string
    led: Rgb
    ledHi: Rgb
    dimSprite: bool
    slash: bool

proc ownerPalette(isRacha, dim: bool): Table[char, Rgb] =
  ## Build the pixel color palette for either the Racha cat badge or Monofuel chip badge.
  if isRacha:
    if dim:
      {
        'O': OutlineCol,
        'C': rgb(0x61504c),
        'L': rgb(0x7c6a64),
        'P': rgb(0x846c72),
        'M': rgb(0x8e8884),
        'N': rgb(0x886870),
        'E': rgb(0x7e725c),
        'W': rgb(0x9a9ea4)
      }.toTable()
    else:
      {
        'O': OutlineCol,
        'C': rgb(0xb3482b), # Warm auburn cat fur
        'L': rgb(0xd96b42), # Ear highlight
        'P': rgb(0xf59eb4), # Inner ear pink
        'M': rgb(0xfae2cc), # Cream muzzle
        'N': rgb(0xf07894), # Pink nose
        'E': rgb(0xf5b82e), # Golden cat eyes
        'W': rgb(0xffffff)  # Eye shine
      }.toTable()
  else:
    if dim:
      {
        'O': OutlineCol,
        'B': rgb(0x2a313c),
        'C': rgb(0x5d6e7e),
        'W': rgb(0x8a9aa8)
      }.toTable()
    else:
      {
        'O': OutlineCol,
        'B': rgb(0x16243d), # Deep navy PCB
        'C': rgb(0x38bdf8), # Bright cyan Monolab M
        'W': rgb(0xdcf4ff)  # Glowing highlight
      }.toTable()

proc hostPalette(st: ComfyStateStyle): Table[char, Rgb] =
  ## Build the state-tinted hardware palette for High-Steel tower or Azem server rack.
  {
    'O': OutlineCol,
    'D': if st.dimSprite: rgb(0x202226) else: rgb(0x1b1e24),
    'G': if st.dimSprite: rgb(0x52555c) else: rgb(0x747a86),
    'W': if st.dimSprite: rgb(0x7c8088) else: rgb(0xd8e0ea),
    'L': st.ledHi,
    'A': st.led
  }.toTable()

proc renderMonolabMenu(outPath: string) =
  ## Render the purple-framed Home key 9 Monolab submenu button.
  var c = newButtonCanvas(ThemeMenu)
  let pal = {
    'O': OutlineCol,
    'L': rgb(0xd8e6f2),
    'S': rgb(0x9ab2c8),
    'C': rgb(0x38bdf8),
    'W': rgb(0xe8fbff),
    'M': rgb(0xc084fc)
  }.toTable()
  c.drawSprite(LabFlaskArt, pal, scale = 2, centerY = 24, centerX = 36)
  c.drawLabel(ThemeMenu, "MONOLAB", "MENU")
  c.saveButtonPng(outPath)

proc renderComfyToggle(outPath: string, isRacha, isAzem: bool, labelTop: string, st: ComfyStateStyle) =
  ## Render one stateful ComfyUI toggle button pairing owner emblem and host hardware sprite.
  var c = newButtonCanvas(st.theme)
  let ownerArt = if isRacha: @MiniRachaBadge else: @MiniMonoBadge
  let hostArt = if isAzem: @ServerRackArt else: @PcTowerArt
  c.drawSprite(ownerArt, ownerPalette(isRacha, st.dimSprite), scale = 2, centerY = 24, centerX = 21)
  c.drawSprite(hostArt, hostPalette(st), scale = 2, centerY = 24, centerX = 51)
  if st.slash:
    c.drawSlash(39, 36, 61, 10, OutlineCol, thickness = 3)
    c.drawSlash(40, 35, 62, 11, rgb(0xffffff), thickness = 2)
  c.drawLabel(st.theme, labelTop, st.tag)
  c.saveButtonPng(outPath)

proc main() =
  ## Generate all 72x72 Knobby-styled Monolab submenu icons into assets/monolab/.
  let dir = currentSourcePath().parentDir().parentDir() / "assets" / "monolab"
  renderMonolabMenu(dir / "menu.png")

  const targets = [
    (file: "racha-hs", isRacha: true, isAzem: false, top: "RACHA HS"),
    (file: "racha-azem", isRacha: true, isAzem: true, top: "RACHA AZ"),
    (file: "monofuel-hs", isRacha: false, isAzem: false, top: "MONO HS"),
    (file: "monofuel-azem", isRacha: false, isAzem: true, top: "MONO AZ")
  ]
  const states = [
    ComfyStateStyle(suffix: "", theme: ThemeSlate, tag: "OFF",
      led: rgb(0x555860), ledHi: rgb(0x747880), dimSprite: true, slash: false),
    ComfyStateStyle(suffix: "-running", theme: ThemeAmber, tag: "WAIT",
      led: rgb(0xf59e0b), ledHi: rgb(0xffdf70), dimSprite: false, slash: false),
    ComfyStateStyle(suffix: "-ready", theme: ThemeGreen, tag: "ON",
      led: rgb(0x4ade80), ledHi: rgb(0xb6f8b0), dimSprite: false, slash: false),
    ComfyStateStyle(suffix: "-unavailable", theme: ThemeRed, tag: "BLOCK",
      led: rgb(0xef4444), ledHi: rgb(0xff9a8a), dimSprite: false, slash: true)
  ]
  const Laptop = [
    "..OOOOOOOOOOOOOO..",
    "..OWWWWWWWWWWWWO..",
    "..OGDDDDDDDDDDGO..",
    "..OGDDDALADDDDGO..",
    "..OGDDALLLADDDGO..",
    "..OGDALLDLLADDGO..",
    "..OGDDALLLADDDGO..",
    "..OGDDDALADDDDGO..",
    "..OGDDDDDDDDDDGO..",
    "..OOOOOOOOOOOOOO..",
    ".OWWWGGGGGGGGWWWO.",
    "OGGGGGGWWWWGGGGLGO",
    ".OOOOOOOOOOOOOOOO."]
  const ThemeStandby = ButtonTheme(
    border: rgb(0xc25e14),
    hi: rgb(0xf58a38),
    lo: rgb(0x7c3405),
    divider: rgb(0x5c2400),
    text: rgb(0xffc082),
    shadow: rgb(0x4d1e00),
    dimTop: false
  )
  const AbsorbStates = [
    ComfyStateStyle(suffix: "", theme: ThemeSlate, tag: "OFF",
      led: rgb(0x555860), ledHi: rgb(0x747880), dimSprite: true, slash: false),
    ComfyStateStyle(suffix: "-running", theme: ThemeAmber, tag: "WAIT",
      led: rgb(0xf59e0b), ledHi: rgb(0xffdf70), dimSprite: false, slash: false),
    ComfyStateStyle(suffix: "-ready", theme: ThemeGreen, tag: "ON",
      led: rgb(0x4ade80), ledHi: rgb(0xb6f8b0), dimSprite: false, slash: false),
    ComfyStateStyle(suffix: "-paused", theme: ThemeStandby, tag: "STBY",
      led: rgb(0xfb923c), ledHi: rgb(0xffd2a6), dimSprite: false, slash: false),
    ComfyStateStyle(suffix: "-unavailable", theme: ThemeRed, tag: "ERR",
      led: rgb(0xef4444), ledHi: rgb(0xff9a8a), dimSprite: false, slash: true)
  ]
  const FastAbsorbSprite = [
    "........OOOOOO....",
    ".......OLLLLLO....",
    "......OLAAAALO....",
    ".OO..OLAAALO......",
    "OWWO.OLAAALOOOO...",
    ".OWWOOLAAAAAAALO..",
    "..OWWO.OOAAAALO...",
    ".OWWO...OLAAALO...",
    "OWWO...OLAAALO....",
    ".OO...OLAAALO.....",
    ".....OLAAALO......",
    ".....OALLO........",
    "......OOO........."
  ]
  for st in states:
    var c = newButtonCanvas(st.theme)
    c.drawSprite(Laptop, hostPalette(st), scale = 3, centerY = 24, centerX = 36)
    if st.slash: c.drawSlash(16, 38, 55, 9, rgb(0xffffff), thickness = 3)
    c.drawLabel(st.theme, "CIELDALAES", st.tag)
    c.saveButtonPng(dir / ("cieldalaes" & st.suffix & ".png"))
  const AfterDarkStates = [
    ComfyStateStyle(suffix: "", theme: ThemeSlate, tag: "OFF",
      led: rgb(0x555860), ledHi: rgb(0x747880), dimSprite: true, slash: false),
    ComfyStateStyle(suffix: "-running", theme: ThemeAmber, tag: "LOAD",
      led: rgb(0xf59e0b), ledHi: rgb(0xffdf70), dimSprite: false, slash: false),
    ComfyStateStyle(suffix: "-ready", theme: ThemeGreen, tag: "ON",
      led: rgb(0x4ade80), ledHi: rgb(0xb6f8b0), dimSprite: false, slash: false),
    ComfyStateStyle(suffix: "-unavailable", theme: ThemeRed, tag: "ERR",
      led: rgb(0xef4444), ledHi: rgb(0xff9a8a), dimSprite: false, slash: true)
  ]
  const CrescentMoonSprite = [
    ".....OOOOO........",
    "...OOLLLLLO.......",
    "..OLAAALOO....O...",
    ".OLAAAO......OWO..",
    ".OLAAO........O...",
    "OLAAO.............",
    "OLAAO.........O...",
    "OLAAO........OWO..",
    ".OLAAO........O...",
    ".OLAAAO.....OO....",
    "..OLAAALOOOOLLO...",
    "...OOLLLLLLLOO....",
    ".....OOOOOOO......"
  ]
  for st in AbsorbStates:
    var c = newButtonCanvas(st.theme)
    c.drawSprite(FastAbsorbSprite, hostPalette(st), scale = 3, centerY = 24, centerX = 36)
    if st.slash:
      c.drawSlash(15, 39, 56, 8, OutlineCol, thickness = 4)
      c.drawSlash(16, 38, 55, 9, rgb(0xffffff), thickness = 2)
    c.drawLabel(st.theme, "FAST ABS", st.tag)
    c.saveButtonPng(dir / ("fast-absorb" & st.suffix & ".png"))
  for st in AfterDarkStates:
    var c = newButtonCanvas(st.theme)
    c.drawSprite(CrescentMoonSprite, hostPalette(st), scale = 3, centerY = 24, centerX = 36)
    if st.slash:
      c.drawSlash(15, 39, 56, 8, OutlineCol, thickness = 4)
      c.drawSlash(16, 38, 55, 9, rgb(0xffffff), thickness = 2)
    c.drawLabel(st.theme, "AFTER DRK", st.tag)
    c.saveButtonPng(dir / ("after-dark" & st.suffix & ".png"))
  for t in targets:
    for st in states:
      renderComfyToggle(dir / (t.file & st.suffix & ".png"), t.isRacha, t.isAzem, t.top, st)
  echo "Generated 72x72 pixel-art Monolab Stream Deck icons in " & dir

when isMainModule:
  main()
