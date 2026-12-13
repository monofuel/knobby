## Generate 72x72 Knobby-styled pixel-art Stream Deck PNGs for the Racha Desktop submenu.

import
  std/[os, tables],
  ./pixel_button

const
  RachaPortraitArt = [
    "..OO........OO..",
    ".OHLO......OLHO.",
    ".OHPLO....OLPHO.",
    ".OHHHHOOOOHHHHO.",
    ".OHHLLHHHHLLHHO.",
    "OHHHHHHHHHHHHHHO",
    "OHHSHHHHHHHHSHHO",
    "OHSSSHHSSHHSSSHO",
    "OGGGGGGGGGGGGGGO",
    "OGWRRGGSSGGRRWGO",
    "OHGGGGSSSSGGGGHO",
    ".OHSSSSSSSSSSHO.",
    "..OOSSSMMMSSOO..",
    "..OKKOCCCCOKKO..",
    ".OKKKKOOOOOKKKO.",
    ".OOOOOOOOOOOOOO."
  ]

  GardenSceneArt = [
    "SSSSSSSSSSSSSSSBBBBBBBBBSSSSSSSS",
    "SSSSPPPPPSSSSSSBBBBBBBBBBBBBSSSS",
    "SSSPPPWWPPSSSSSSBBWWBBBBBBBBBBSS",
    "SSPPPWWWWPPSSSSBBBBBBBBBBBBBBBBB",
    "SSPPWWWWPPPTTRRRRRRRRRRRRRTTBBBB",
    "SSSPPPPPPPPTTRRRRRRRRRRRRRTTBBBB",
    "SSSSSTTTTTTBBOORROOOOOORROOBBBBB",
    "MMMMMMTTTTMBBOORROOOOOORROOBBMMM",
    "MMMMMMTTTMMMBOORRMMMMMMOORROMMMM",
    "GGGGGGGGGGGOORROOGGGGGGOORROOGGG",
    "GGGGGGGGGGGOORROOGGGGGGOORROOGGG",
    "GGGGGGGGGCCCCCCCCGGGGGGGGGGGGGGG",
    "GGGGGGGGCCWWCCCCCCGGGGGGGGGGGGGG",
    "GGGGGGGCCCCCCCCCCGGGGGGGGGGGGGGG",
    "GGGGGGCCCCCWWCCCCCGGGGGGGGGGGGGG",
    "GGGGGCCCCCCCCCCCCCCGGGGGGGGGGGGG"
  ]

  QuipBubbleArt = [
    "..OO......OO....",
    ".OPOO....OOPO...",
    ".OOWOOOOOOWOO...",
    "OOWWWWWWWWWWWOO.",
    "OWWWYYYYWWWWWWO.",
    "OWWYYYYYYWWWWWO.",
    "OWWWYYYYWWPPWWO.",
    "OWWWWWWWWWWWWWO.",
    "OOWWWWWWWWWWWOO.",
    ".OOOOOOWWOOOOO..",
    ".....OOWO.......",
    "....OOWO........",
    "....OOO........."
  ]

  MonkKimonoArt = [
    "....OOOOOOOO....",
    "...OIKKOOOKIO...",
    "..OIIKWWWWKIIO..",
    ".OIIIKKWWKKIIIO.",
    "OIIIIIIKKIIIIIIO",
    "OIIOOIIKKIIOOIIO",
    ".OO.OLLLLLLO.OO.",
    "....OLWWWWLO....",
    "....OLLLLLLO....",
    "...OIIIYYIIIO...",
    "...OIIIYYIIIO...",
    "..OIIIIOOIIIIO..",
    "..OIIIIOOIIIIO..",
    "..OOOOOOOOOOOO.."
  ]

  SageRobeArt = [
    "....OOOOOOOO....",
    "...OTTTWWTTTO...",
    "..OTTTWCCWTTTO..",
    ".OTTTTWCCWTTTTO.",
    "OTTTTTTGGTTTTTTO",
    "OTTOOTTTTTTOOTTO",
    ".OO.OTTTTTTO.OO.",
    "....OGGGGGGO....",
    "...OTTTWWTTTO...",
    "...OTTTWWTTTO...",
    "..OTTTTWWTTTTO..",
    "..OTTTTOOTTTTO..",
    "..OOOOOOOOOOOO.."
  ]

  SageNoulithsArt = [
    "..OO........OO..",
    ".OCCO......OCCO.",
    ".OCWO..OO..OWCO.",
    "OOCWO.OCCO.OWCOO",
    "OSCWOOOCWOOOWCSO",
    ".OSWO.OCWO.OWSO.",
    ".OSSO.OSWO.OSSO.",
    "..OO..OSWO..OO..",
    "......OSSO......",
    ".......OO......."
  ]

  GatherHatArt = [
    "......OOOO......",
    ".....OYYYYO.....",
    "....OYWWWWYO....",
    "...OYYYYYYYYO...",
    "...OYYYYYYYYO...",
    "..OOGGGGGGGGOO..",
    ".OYYYYYYYYYYYYO.",
    "OYYYYYYYYYYYYYYO",
    "OYYBBBBBBBBBBYYO",
    ".OOOOOOOOOOOOOO."
  ]

  GlassesArt = [
    "................",
    ".OOOOOO..OOOOOO.",
    "ORRRRRROORRRRRRO",
    "ORWWCCROORWWCCRO",
    "ORWCCCROORWCCCRO",
    "ORCCCCROORCCCCRO",
    "ORRRRRROORRRRRRO",
    ".OOOOOO..OOOOOO."
  ]

  NextCycleArt = [
    ".....OOOOOO.....",
    "...OOCCCCCCOO...",
    "..OCCWWWWWWCCO..",
    ".OCWO......OWOO.",
    ".OCWO......OOCO.",
    "OOCWOO....OOCWCO",
    "OCWWCO....OCCCCO",
    ".OOOO......OOOO.",
    ".OCOO......OWCO.",
    "..OCCWWWWWWCCO..",
    "...OOCCCCCCOO...",
    ".....OOOOOO....."
  ]

type
  ToggleStyle = object
    suffix: string
    theme: ButtonTheme
    tag: string
    dimSprite: bool
    warmTint: bool
    slash: bool
    check: bool

proc rachaPalette(dim, warm: bool): Table[char, Rgb] =
  ## Build the pixel palette for Racha's Miqo'te portrait in full color, amber pending, or dimmed off state.
  if dim:
    {
      'O': OutlineCol,
      'H': rgb(0x5b4a48),
      'L': rgb(0x756462),
      'P': rgb(0x78656a),
      'S': rgb(0x8d8884),
      'G': rgb(0x6c4b4e),
      'R': rgb(0x3a3b42),
      'W': rgb(0x96989e),
      'M': rgb(0x6e6062),
      'K': rgb(0x454656),
      'C': rgb(0x5b7078)
    }.toTable()
  elif warm:
    {
      'O': OutlineCol,
      'H': rgb(0xb8522e),
      'L': rgb(0xe6884c),
      'P': rgb(0xffb4a2),
      'S': rgb(0xffe0c2),
      'G': rgb(0xe84838),
      'R': rgb(0x4a2424),
      'W': rgb(0xfffbe0),
      'M': rgb(0xe88a78),
      'K': rgb(0x6b4aa8),
      'C': rgb(0xffd36a)
    }.toTable()
  else:
    {
      'O': OutlineCol,
      'H': rgb(0x9c3d28), # Auburn hair
      'L': rgb(0xc95f3c), # Hair highlight
      'P': rgb(0xf4a4b8), # Cat ear inner pink
      'S': rgb(0xf8d7c0), # Skin
      'G': rgb(0xd93838), # Red glasses
      'R': rgb(0x4a2028), # Dark ruby eyes
      'W': rgb(0xffffff), # Lens / eye shine
      'M': rgb(0xd97d78), # Smile
      'K': rgb(0x483888), # Indigo kimono
      'C': rgb(0x38d8e8)  # Choker crystal
    }.toTable()

proc gardenPalette(st: ToggleStyle): Table[char, Rgb] =
  ## Build the scenic Japanese garden miniature palette matching the current toggle state.
  if st.dimSprite:
    {
      'S': rgb(0x2d333d),
      'B': rgb(0x353b46),
      'W': rgb(0x7c828c),
      'P': rgb(0x646872),
      'T': rgb(0x343234),
      'R': rgb(0x5c4648),
      'O': OutlineCol,
      'M': rgb(0x343e38),
      'G': rgb(0x3a463e),
      'C': rgb(0x42525c)
    }.toTable()
  elif st.warmTint:
    {
      'S': rgb(0x6b3a58),
      'B': rgb(0xd98448),
      'W': rgb(0xffeab0),
      'P': rgb(0xf8a4b8),
      'T': rgb(0x4d3428),
      'R': rgb(0xd93828),
      'O': OutlineCol,
      'M': rgb(0x486e34),
      'G': rgb(0x5c8c38),
      'C': rgb(0xd9a848)
    }.toTable()
  else:
    {
      'S': rgb(0x4287d6), # Sky blue
      'B': rgb(0x6cb4f0), # Horizon sky
      'W': rgb(0xfff2f6), # Sakura highlight / water glint
      'P': rgb(0xf898b8), # Cherry blossom pink
      'T': rgb(0x523828), # Tree trunk
      'R': rgb(0xd93025), # Vermilion torii
      'O': OutlineCol,
      'M': rgb(0x2f6e34), # Distant green hill
      'G': rgb(0x4ca644), # Lush grass
      'C': rgb(0x289cc4)  # Koi stream teal
    }.toTable()

proc renderRachaMenu(outPath: string) =
  ## Render the purple-framed Home key 10 Racha submenu button.
  var c = newButtonCanvas(ThemeMenu)
  c.drawSprite(RachaPortraitArt, rachaPalette(dim = false, warm = false), scale = 2, centerY = 24, centerX = 36)
  c.drawLabel(ThemeMenu, "RACHA", "MENU")
  c.saveButtonPng(outPath)

proc renderMateToggle(outPath: string, st: ToggleStyle) =
  ## Render one stateful Racha Desktop Mate toggle face.
  var c = newButtonCanvas(st.theme)
  c.drawSprite(RachaPortraitArt, rachaPalette(st.dimSprite, st.warmTint), scale = 2, centerY = 24, centerX = 36)
  if st.check:
    # Subtle green active check mark in lower-right corner of the icon panel (like setup-minecraft-active).
    let chk = rgb(0xb6f08e)
    c.fillRect(54, 36, 2, 2, chk)
    c.fillRect(56, 38, 2, 2, chk)
    c.fillRect(58, 36, 2, 2, chk)
    c.fillRect(60, 34, 2, 2, chk)
  if st.slash:
    c.drawSlash(16, 38, 54, 10, OutlineCol, thickness = 3)
    c.drawSlash(17, 37, 55, 11, rgb(0xffffff), thickness = 2)
  c.drawLabel(st.theme, "MATE", st.tag)
  c.saveButtonPng(outPath)

proc renderGardenToggle(outPath: string, st: ToggleStyle) =
  ## Render one stateful Living Triptych Garden toggle face with a full-width miniature landscape.
  var c = newButtonCanvas(st.theme)
  let pal = gardenPalette(st)
  # Fill upper panel (x=4..67, y=4..44) with crisp 2x2 miniature garden scene.
  for ry in 0 ..< GardenSceneArt.len:
    for rx in 0 ..< GardenSceneArt[ry].len:
      let ch = GardenSceneArt[ry][rx]
      if pal.hasKey(ch):
        c.fillRect(4 + rx * 2, 7 + ry * 2, 2, 2, pal[ch])
  # Top sky strip y=4..6 and bottom grass strip y=39..44 to fill cleanly edge-to-edge.
  c.fillRect(4, 4, 64, 3, pal['S'])
  c.fillRect(4, 39, 64, 6, pal['G'])
  c.fillRect(14, 39, 28, 6, pal['C'])
  if st.slash:
    c.drawSlash(14, 39, 56, 9, OutlineCol, thickness = 3)
    c.drawSlash(15, 38, 57, 10, rgb(0xffffff), thickness = 2)
  c.drawLabel(st.theme, "GARDEN", st.tag)
  c.saveButtonPng(outPath)

proc renderActionIcon(outPath: string, art: openArray[string], pal: Table[char, Rgb],
    label: string, scale = 2) =
  ## Render a standard green-framed Knobby action button with a centered pixel-art sprite.
  var c = newButtonCanvas(ThemeGreen)
  c.drawSprite(art, pal, scale = scale, centerY = 24, centerX = 36)
  c.drawLabel(ThemeGreen, label)
  c.saveButtonPng(outPath)

proc main() =
  ## Generate all 72x72 Knobby-styled Racha submenu icons into assets/racha/.
  let dir = currentSourcePath().parentDir().parentDir() / "assets" / "racha"
  renderRachaMenu(dir / "menu.png")

  const states = [
    ToggleStyle(suffix: "", theme: ThemeSlate, tag: "OFF", dimSprite: true),
    ToggleStyle(suffix: "-running", theme: ThemeAmber, tag: "WAIT", warmTint: true),
    ToggleStyle(suffix: "-ready", theme: ThemeGreen, tag: "ON", check: true),
    ToggleStyle(suffix: "-unavailable", theme: ThemeRed, tag: "ERR", slash: true)
  ]
  for st in states:
    renderMateToggle(dir / ("desktop" & st.suffix & ".png"), st)
    renderGardenToggle(dir / ("garden" & st.suffix & ".png"), st)

  renderActionIcon(dir / "quip.png", QuipBubbleArt, {
    'O': OutlineCol,
    'W': rgb(0xf8f0f6),
    'P': rgb(0xf472b6),
    'Y': rgb(0xfacc15)
  }.toTable(), "QUIP")

  renderActionIcon(dir / "outfit-monk.png", MonkKimonoArt, {
    'O': OutlineCol,
    'I': rgb(0x4c3c9c),
    'K': rgb(0x31246e),
    'L': rgb(0xc4b5fd),
    'W': rgb(0xf5f3ff),
    'Y': rgb(0xfacc15)
  }.toTable(), "MONK")

  renderActionIcon(dir / "outfit-sage.png", SageRobeArt, {
    'O': OutlineCol,
    'T': rgb(0x14949a),
    'W': rgb(0xe6fffa),
    'C': rgb(0x38e8e0),
    'G': rgb(0xf5c542)
  }.toTable(), "SAGE")

  renderActionIcon(dir / "outfit-sage-w.png", SageNoulithsArt, {
    'O': OutlineCol,
    'C': rgb(0x2dd4bf),
    'W': rgb(0xe0fffb),
    'S': rgb(0x94a3b8)
  }.toTable(), "SAGE+W", scale = 3)

  renderActionIcon(dir / "outfit-gather.png", GatherHatArt, {
    'O': OutlineCol,
    'Y': rgb(0xd9a441),
    'W': rgb(0xfef08a),
    'G': rgb(0x3ca342),
    'B': rgb(0x8c5a28)
  }.toTable(), "GATHER", scale = 3)

  renderActionIcon(dir / "outfit-small.png", GlassesArt, {
    'O': OutlineCol,
    'R': rgb(0xe11d48),
    'C': rgb(0x93c5fd),
    'W': rgb(0xffffff)
  }.toTable(), "SMALL+G", scale = 3)

  renderActionIcon(dir / "outfit-next.png", NextCycleArt, {
    'O': OutlineCol,
    'C': rgb(0x38bdf8),
    'W': rgb(0xe0f2fe)
  }.toTable(), "NEXT")

  echo "Generated 72x72 pixel-art Racha Stream Deck icons in " & dir

when isMainModule:
  main()
