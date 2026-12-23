import
  std/[math, os, strutils, tables],
  pixie

type
  Tone = enum
    ## Frame and accent palette shared by every icon variant.
    GreenTone, RedTone, AmberTone, GreyTone, PurpleTone
  Sprite = seq[string]
  Icon = object
    name, label: string
    tone: Tone
    sprite: Sprite
    colors: Table[char, ColorRGBX]

const
  OutputDirectory = currentSourcePath().parentDir().parentDir().parentDir().parentDir() /
    "assets" / "obs"
  Size = 72
  Border = 4
  Texel = 4
  SpriteScale = 2
  SpriteTop = 10
  FontScale = 2
  GlyphHeight = 7
  GlyphGap = 1
  LabelTop = 50
  LabelBandTop = 45
  CompactScale = 2
  CompactBandTop = LabelBandTop + Border div 2
  CompactBandBottom = Size - Border - 1
  CompactRowTops = [CompactBandTop, CompactBandTop + 11]
  CompactSingleTop = 52
  CompactFont = {
    ' ': @[".", ".", ".", ".", "."],
    '0': @["###", "#.#", "#.#", "#.#", "###"],
    '1': @[".#.", "##.", ".#.", ".#.", "###"],
    '2': @["###", "..#", "###", "#..", "###"],
    '3': @["###", "..#", "###", "..#", "###"],
    '4': @["#.#", "#.#", "###", "..#", "..#"],
    '5': @["###", "#..", "###", "..#", "###"],
    '6': @["###", "#..", "###", "#.#", "###"],
    '7': @["###", "..#", "..#", ".#.", ".#."],
    '8': @["###", "#.#", "###", "#.#", "###"],
    '9': @["###", "#.#", "###", "..#", "###"],
    '.': @[".", ".", ".", ".", "#"],
    'A': @[".#.", "#.#", "###", "#.#", "#.#"],
    'B': @["##.", "#.#", "##.", "#.#", "##."],
    'C': @[".##", "#..", "#..", "#..", ".##"],
    'D': @["##.", "#.#", "#.#", "#.#", "##."],
    'E': @["###", "#..", "##.", "#..", "###"],
    'F': @["###", "#..", "##.", "#..", "#.."],
    'G': @[".##", "#..", "#.#", "#.#", ".##"],
    'H': @["#.#", "#.#", "###", "#.#", "#.#"],
    'I': @["#", "#", "#", "#", "#"],
    'K': @["#.#", "#.#", "##.", "#.#", "#.#"],
    'L': @["#..", "#..", "#..", "#..", "###"],
    'M': @["#...#", "##.##", "#.#.#", "#...#", "#...#"],
    'N': @["#..#", "##.#", "#.##", "#..#", "#..#"],
    'O': @["###", "#.#", "#.#", "#.#", "###"],
    'P': @["##.", "#.#", "##.", "#..", "#.."],
    'R': @["##.", "#.#", "##.", "#.#", "#.#"],
    'S': @[".##", "#..", ".#.", "..#", "##."],
    'T': @["###", ".#.", ".#.", ".#.", ".#."],
    'U': @["#.#", "#.#", "#.#", "#.#", "###"],
    'V': @["#.#", "#.#", "#.#", "#.#", ".#."],
    'W': @["#...#", "#...#", "#.#.#", "#.#.#", ".#.#."],
    'X': @["#.#", "#.#", ".#.", "#.#", "#.#"],
    'Y': @["#.#", "#.#", ".#.", ".#.", ".#."]}.toTable
  Seed = 0x2f6e2b1'u32
  ChatSprite = @[
    "................", "..############..", ".#hhhhhhhhhhhh#.", ".#hrrrrrrrrrrr#.",
    ".#rrrrrrrrrrrr#.", ".#rr##rrrr##rr#.", ".#rr##rrrr##rr#.", ".#rrrrrrrrrrrr#.",
    ".#rrr######rrr#.", ".#rrrrrrrrrrrd#.", ".#dddddddddddd#.", "..####rr######..",
    "......rr#.......", "......r#........", "................", "................"]
  SymbolCenter = (Border + LabelBandTop) div 2
  GraphWidth = 48
  GraphHeight = 32
  GraphInset = 4
  GraphLogitLimit = 4.5
  GearCells = 16
  GearTeeth = 8
  GearToothHalfWidth = 0.24
  GearBodyRadius = 5.4
  GearToothRadius = 7.9
  GearHoleRadius = 2.4
  Font = {
    '0': @[".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
    '1': @["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
    '8': @[".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
    'A': @[".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    'B': @["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
    'C': @[".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
    'D': @["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
    'E': @["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
    'F': @["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
    'G': @[".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".###."],
    'I': @["###", ".#.", ".#.", ".#.", ".#.", ".#.", "###"],
    'K': @["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
    'H': @["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    'L': @["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
    'M': @["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
    'N': @["#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"],
    'O': @[".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    'P': @["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
    'R': @["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
    'W': @["#...#", "#...#", "#...#", "#.#.#", "#.#.#", "##.##", "#...#"],
    'S': @[".####", "#....", "#....", ".###.", "....#", "....#", "####."],
    'T': @["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
    'U': @["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    'V': @["#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.."],
    'X': @["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"],
    'Y': @["#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."],
    '/': @["....#", "....#", "...#.", "..#..", ".#...", "#....", "#...."]}.toTable
  RecordSprite = @[
    "................",
    ".....######.....",
    "...##rrrrrr##...",
    "..#rrrrrrrrrr#..",
    "..#rrhhrrrrrr#..",
    ".#rrhhrrrrrrrr#.",
    ".#rrhrrrrrrrrr#.",
    ".#rrrrrrrrrrrr#.",
    ".#rrrrrrrrrrrd#.",
    ".#rrrrrrrrrrrd#.",
    ".#rrrrrrrrrrdd#.",
    "..#rrrrrrrrdd#..",
    "..#rrrrrrddd#...",
    "...##rrdddd##...",
    ".....######.....",
    "................"]
  RecordRingSprite = @[
    "................",
    ".....######.....",
    "...##rrrrrr##...",
    "..#rr######rr#..",
    "..#r#......#r#..",
    ".#r#........#r#.",
    ".#r#........#r#.",
    ".#r#........#r#.",
    ".#r#........#r#.",
    ".#r#........#r#.",
    ".#r#........#r#.",
    "..#r#......#r#..",
    "..#rr######rr#..",
    "...##rrrrrr##...",
    ".....######.....",
    "................"]
  RecordPausedSprite = @[
    "................",
    ".....######.....",
    "...##rrrrrr##...",
    "..#rrrrrrrrrr#..",
    "..#rrrrrrrrrr#..",
    ".#rrrhhrrhhrrr#.",
    ".#rrrhhrrhhrrr#.",
    ".#rrrhhrrhhrrr#.",
    ".#rrrhhrrhhrrr#.",
    ".#rrrhhrrhhrrd#.",
    ".#rrrhhrrhhrdd#.",
    "..#rrrrrrrrdd#..",
    "..#rrrrrrrddd#..",
    "...##rrdddd##...",
    ".....######.....",
    "................"]
  PauseSprite = @[
    "................",
    "...####..####...",
    "...#hh#..#hh#...",
    "...#hr#..#hr#...",
    "...#rr#..#rr#...",
    "...#rr#..#rr#...",
    "...#rr#..#rr#...",
    "...#rr#..#rr#...",
    "...#rr#..#rr#...",
    "...#rr#..#rr#...",
    "...#rr#..#rr#...",
    "...#rd#..#rd#...",
    "...#dd#..#dd#...",
    "...####..####...",
    "................",
    "................"]
  MicSprite = @[
    "......####......",
    ".....#hhrr#.....",
    ".....#hrrr#.....",
    ".....#rrrr#.....",
    ".....#rrrr#.....",
    "...s.#rrrd#.s...",
    "...s.#rrdd#.s...",
    "...s..####..s...",
    "...ss......ss...",
    "....ss....ss....",
    "......ssss......",
    ".......ss.......",
    ".......ss.......",
    ".....ssssss.....",
    "................",
    "................"]
  MicMutedSprite = @[
    "......####....xx",
    ".....#hhrr#..xx.",
    ".....#hrrr#.xx..",
    ".....#rrrr#xx...",
    ".....#rrrrxx....",
    "...s.#rrrxx.s...",
    "...s.#rrxx#.s...",
    "...s..#xx#..s...",
    "...ss.xx...ss...",
    "....sxx...ss....",
    "....xxssss......",
    "...xx..ss.......",
    "..xx...ss.......",
    ".xx..ssssss.....",
    "xx..............",
    "................"]
  CameraSprite = @[
    "................",
    "..####..####....",
    ".#hhrr##hhrr#...",
    ".#hrrr##hrrr#...",
    "..####..####....",
    "##########......",
    "#hhhrrrrrr#.##..",
    "#hrrrrrrrr##d#..",
    "#rrrr##rrr#dd#..",
    "#rrr#ll#rr#dd#..",
    "#rrrr##rrr##d#..",
    "#rrrrrrrrd#.##..",
    "#ddddddddd#.....",
    "##########......",
    "................",
    "................"]
  HomeSprite = @[
    "................",
    ".......##.......",
    "......#hh#..##..",
    ".....#hrrh#.#d#.",
    "....#hrrrrh##d#.",
    "...#hrrrrrrh#d#.",
    "..#hrrrrrrrrh#..",
    ".#hrrrrrrrrrrh#.",
    "..#rrrrrrrrrrd..",
    "..#rrr##rrrrrd..",
    "..#rrr#d#rrrrd..",
    "..#rrr#d#rrrrd..",
    "..#rrr#d#rrrrd..",
    "..#ddd#d#ddddd..",
    "..############..",
    "................"]
  BackSprite = @[
    "................",
    "......##........",
    ".....#h#........",
    "....#hr#........",
    "...#hrr#######..",
    "..#hrrrrrrrrrr#.",
    ".#hrrrrrrrrrrr#.",
    ".#rrrrrrrrrrrr#.",
    "..#rrrdddddddd#.",
    "...#rrd#######..",
    "....#rd#........",
    ".....#d#........",
    "......##........",
    "................",
    "................",
    "................"]
  OpenSprite = @[
    "................",
    "..############..",
    "..#hhhhhhhhhh#..",
    "..#hrrrrrrrrr#..",
    "..############..",
    "..#llllllllll#..",
    "..#llllllllll#..",
    "..#lllll#llll#..",
    "..#llll#h#lll#..",
    "..#lll#hrr#ll#..",
    "..#ll#hrrrr#l#..",
    "..#lll##r##ll#..",
    "..#llll#d#lll#..",
    "..#llll###lll#..",
    "..############..",
    "................"]
  BarrierSprite = @[
    "................",
    ".....######.....",
    "...##rrrrrr##...",
    "..#rr######rr#..",
    "..#r#....#rr#...",
    ".#r#....#rr#r#..",
    ".#r#...#rr#.#r#.",
    ".#r#..#rr#..#r#.",
    ".#r#.#rr#...#r#.",
    ".#r##rr#....#r#.",
    "..##rr#....#r#..",
    "..#rr#....#r#...",
    "..#rr######r#...",
    "...##rrrrrr##...",
    ".....######.....",
    "................"]

proc rgb(value: string): ColorRGBX =
  ## Parse a #RRGGBB palette entry into an opaque pixel.
  let hex = value.strip(chars = {'#'})
  rgbx(fromHex[uint8](hex[0..1]), fromHex[uint8](hex[2..3]), fromHex[uint8](hex[4..5]), 255)

proc shade(color: ColorRGBX, amount: int): ColorRGBX =
  ## Lighten or darken a pixel by a fixed amount per channel.
  rgbx(uint8(clamp(color.r.int + amount, 0, 255)), uint8(clamp(color.g.int + amount, 0, 255)),
    uint8(clamp(color.b.int + amount, 0, 255)), 255)

proc frameColor(tone: Tone): ColorRGBX =
  ## Return the frame color that announces an icon's state at a glance.
  case tone
  of GreenTone: rgb("#4c8a2a")
  of RedTone: rgb("#b3261e")
  of AmberTone: rgb("#d9901f")
  of GreyTone: rgb("#5b5d61")
  of PurpleTone: rgb("#7a3fb8")

proc labelColor(tone: Tone): ColorRGBX =
  ## Return the label ink that matches a state tone.
  case tone
  of GreenTone: rgb("#b6f08e")
  of RedTone: rgb("#ff8a78")
  of AmberTone: rgb("#ffd36a")
  of GreyTone: rgb("#a4a6aa")
  of PurpleTone: rgb("#dcb4ff")

proc noise(x, y: int): uint32 =
  ## Return a deterministic per-texel hash so regenerated icons are byte-identical.
  var value = Seed xor (uint32(x) * 0x9e3779b1'u32) xor (uint32(y) * 0x85ebca77'u32)
  value = value xor (value shr 15)
  value = value * 0x2c1b3c6d'u32
  value xor (value shr 12)

proc fillStone(image: Image, tone: Tone) =
  ## Fill the key with a block-textured stone face, a darker label band, and a beveled frame.
  let
    stone = if tone == GreyTone: [rgb("#3c3d40"), rgb("#434447"), rgb("#38393b"), rgb("#47484b")]
      else: [rgb("#5a5b5e"), rgb("#636467"), rgb("#55565a"), rgb("#6b6c6f")]
    band = [rgb("#26272a"), rgb("#2b2c2f"), rgb("#232427"), rgb("#2f3033")]
  for y in 0..<Size:
    for x in 0..<Size:
      let
        index = int(noise(x div Texel, y div Texel) mod 4)
        palette = if y >= LabelBandTop + Border div 2: band else: stone
      image[x, y] = palette[index]
  let
    frame = tone.frameColor()
    light = frame.shade(48)
    dark = frame.shade(-56)
  for y in 0..<Size:
    for x in 0..<Size:
      let edge = min(min(x, y), min(Size - 1 - x, Size - 1 - y))
      if edge >= Border: continue
      if edge == 0:
        image[x, y] = rgb("#111214")
      elif x - 1 < Border and y >= x and Size - 1 - y >= x or y - 1 < Border and x >= y and Size - 1 - x >= y:
        image[x, y] = if edge == 1: light else: frame
      else:
        image[x, y] = if edge == 1: dark else: frame
  for x in Border..<Size - Border:
    image[x, LabelBandTop] = frame.shade(-80)
    image[x, LabelBandTop + 1] = frame.shade(-80)

proc drawSprite(image: Image, sprite: Sprite, colors: Table[char, ColorRGBX],
    top = SpriteTop, left = -1) =
  ## Draw a sprite at a whole-pixel scale, centered unless its left edge is supplied.
  let
    width = sprite[0].len * SpriteScale
    startX = if left < 0: (Size - width) div 2 else: left
  for row, line in sprite:
    for column, symbol in line:
      if symbol == '.': continue
      let color = colors[symbol]
      for dy in 0..<SpriteScale:
        for dx in 0..<SpriteScale:
          image[startX + column * SpriteScale + dx, top + row * SpriteScale + dy] = color

proc labelWidth(text: string): int =
  ## Measure a label in logical font pixels, including inter-glyph gaps.
  for index, character in text:
    if index > 0: result += GlyphGap
    result += Font[character][0].len

proc drawLabel(image: Image, text: string, color: ColorRGBX) =
  ## Draw a centered label with a hard one-texel shadow and no antialiasing.
  let
    width = labelWidth(text) * FontScale
    left = (Size - width) div 2
  doAssert width <= Size - 2 * Border - 2, "Label is too wide: " & text
  let shadow = color.shade(-150)
  for (offset, ink) in [(FontScale, shadow), (0, color)]:
    var x = left
    for character in text:
      let glyph = Font[character]
      for row in 0..<GlyphHeight:
        for column, symbol in glyph[row]:
          if symbol != '#': continue
          for dy in 0..<FontScale:
            for dx in 0..<FontScale:
              image[x + column * FontScale + dx + offset, LabelTop + row * FontScale + dy + offset] = ink
      x += (glyph[0].len + GlyphGap) * FontScale

proc drawCompactLabel(image: Image, lines: openArray[string], color: ColorRGBX) =
  ## Draw one or two centered 5-row label lines in the label band with a one-pixel shadow.
  doAssert lines.len in 1..2, "Compact labels have one or two lines."
  let shadow = color.shade(-150)
  for index, text in lines:
    var width = 0
    for position, character in text:
      if position > 0: width += GlyphGap
      width += CompactFont[character][0].len
    width *= CompactScale
    doAssert width <= Size - 2 * Border - 2, "Compact label is too wide: " & text
    let top = if lines.len == 1: CompactSingleTop else: CompactRowTops[index]
    for (offset, ink) in [(1, shadow), (0, color)]:
      var x = (Size - width) div 2
      for character in text:
        let glyph = CompactFont[character]
        for row, line in glyph:
          for column, symbol in line:
            if symbol != '#': continue
            for dy in 0..<CompactScale:
              for dx in 0..<CompactScale:
                let y = top + row * CompactScale + dy + offset
                if y <= CompactBandBottom:
                  image[x + column * CompactScale + dx + offset, y] = ink
        x += (glyph[0].len + GlyphGap) * CompactScale

proc palette(outline, fill, highlight, dark: string, extra: openArray[(char, string)] = []):
    Table[char, ColorRGBX] =
  ## Build a sprite palette: outline, fill, highlight, and shadow plus optional extras.
  result = {'#': rgb(outline), 'r': rgb(fill), 'h': rgb(highlight), 'd': rgb(dark)}.toTable
  for (key, value) in extra: result[key] = rgb(value)

proc icons(): seq[Icon] =
  ## Describe every OBS key face: names are the asset contract consumed by configuration.
  let
    redstone = palette("#2a0605", "#d42a1e", "#ff7a5c", "#8a130d")
    ring = palette("#2a0605", "#c0322a", "#ff7a5c", "#8a130d")
    amber = palette("#2e1c04", "#f0a32a", "#ffe08a", "#b06a12")
    emerald = palette("#0f2a0a", "#5fb83a", "#a6e67a", "#2f7a1c", [('s', "#c8cace")])
    stone = palette("#1a1b1d", "#9a9ca0", "#c8cace", "#66686c")
    pale = palette("#1a1b1d", "#d9dbe0", "#ffffff", "#9a9ca0")
    greyed = palette("#1e1f21", "#6a6c70", "#84868a", "#4c4d50")
    coin = palette("#2e1c04", "#f0a32a", "#3a2408", "#b06a12")
    camera = palette("#0f2a0a", "#5fb83a", "#a6e67a", "#2f7a1c", [('l', "#d9dbe0")])
    openFace = palette("#0f2a0a", "#5fb83a", "#a6e67a", "#2f7a1c", [('l', "#2a3b4c")])
    muted = palette("#2a0605", "#d42a1e", "#ff7a5c", "#8a130d", [('x', "#f2f2f2"), ('s', "#8e9094")])
  @[
    Icon(name: "menu-obs", label: "OBS", tone: PurpleTone, sprite: CameraSprite, colors: camera),
    Icon(name: "minecraft-launch", label: "PRISM", tone: GreyTone, sprite: OpenSprite, colors: openFace),
    Icon(name: "minecraft-1080-needed", label: "1080", tone: AmberTone, sprite: OpenSprite, colors: openFace),
    Icon(name: "minecraft-1080", label: "1080", tone: GreenTone, sprite: OpenSprite, colors: openFace),
    Icon(name: "back", label: "BACK", tone: PurpleTone, sprite: BackSprite, colors: pale),
    Icon(name: "record-idle", label: "REC", tone: GreenTone, sprite: RecordRingSprite, colors: ring),
    Icon(name: "record-recording", label: "REC", tone: RedTone, sprite: RecordSprite, colors: redstone),
    Icon(name: "record-paused", label: "REC", tone: AmberTone, sprite: RecordPausedSprite, colors: coin),
    Icon(name: "record-unavailable", label: "REC", tone: GreyTone, sprite: RecordRingSprite, colors: greyed),
    Icon(name: "pause-idle", label: "PAUSE", tone: GreyTone, sprite: PauseSprite, colors: greyed),
    Icon(name: "pause-running", label: "PAUSE", tone: GreenTone, sprite: PauseSprite, colors: pale),
    Icon(name: "pause-paused", label: "PAUSE", tone: AmberTone, sprite: PauseSprite, colors: amber),
    Icon(name: "mic-enabled", label: "MIC", tone: GreenTone, sprite: MicSprite, colors: emerald),
    Icon(name: "mic-muted", label: "MUTED", tone: RedTone, sprite: MicMutedSprite, colors: muted),
    Icon(name: "obs-idle", label: "OBS", tone: GreyTone, sprite: OpenSprite, colors: openFace),
    Icon(name: "obs-open", label: "OBS", tone: GreenTone, sprite: OpenSprite, colors: openFace),
    Icon(name: "unavailable", label: "OFF", tone: GreyTone, sprite: BarrierSprite, colors: stone)]

proc render(icon: Icon): Image =
  ## Render one 72x72 key face at native pixels.
  result = newImage(Size, Size)
  result.fillStone(icon.tone)
  result.drawSprite(icon.sprite, icon.colors)
  result.drawLabel(icon.label, icon.tone.labelColor())

proc outlinedSprite(mask: seq[seq[bool]]): Sprite =
  ## Convert a padded fill mask into a sprite with outline, edge bevel, and dark enclosed holes.
  let
    height = mask.len
    width = mask[0].len
  var outside = newSeq[seq[bool]](height)
  for row in 0..<height: outside[row] = newSeq[bool](width)
  var pending = @[(0, 0)]
  while pending.len > 0:
    let (x, y) = pending.pop()
    if x < 0 or y < 0 or x >= width or y >= height or outside[y][x] or mask[y][x]: continue
    outside[y][x] = true
    pending.add([(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)])
  for y in 0..<height:
    var line = ""
    for x in 0..<width:
      let
        filled = proc (dx, dy: int): bool =
          x + dx in 0..<width and y + dy in 0..<height and mask[y + dy][x + dx]
        open = proc (dx, dy: int): bool =
          x + dx notin 0..<width or y + dy notin 0..<height or outside[y + dy][x + dx]
      if mask[y][x]:
        line.add(if open(0, -1) or open(-1, 0): 'h' elif open(0, 1) or open(1, 0): 'd' else: 'r')
      elif not outside[y][x]:
        line.add('e')
      elif filled(1, 0) or filled(-1, 0) or filled(0, 1) or filled(0, -1) or
          filled(1, 1) or filled(-1, -1) or filled(1, -1) or filled(-1, 1):
        line.add('#')
      else:
        line.add('.')
    result.add(line)

proc paddedMask(columns, rows: int): seq[seq[bool]] =
  ## Return an empty mask with a one-cell transparent margin for the outline.
  result = newSeq[seq[bool]](rows + 2)
  for row in 0..rows + 1: result[row] = newSeq[bool](columns + 2)

proc gearSprite(): Sprite =
  ## Build a symmetric settings gear from polar geometry.
  var mask = paddedMask(GearCells, GearCells)
  let center = (GearCells - 1) / 2
  for row in 0..<GearCells:
    for column in 0..<GearCells:
      let
        dx = column.float - center
        dy = row.float - center
        radius = hypot(dx, dy)
        step = 2 * PI / GearTeeth
        angle = floorMod(arctan2(dy, dx) + step / 2, step) - step / 2
        tooth = abs(angle) * radius <= GearToothHalfWidth * GearToothRadius
      mask[row + 1][column + 1] = radius >= GearHoleRadius and
        (radius <= GearBodyRadius or tooth and radius <= GearToothRadius)
  outlinedSprite(mask)

proc centeredTop(sprite: Sprite): int =
  ## Return the top edge that vertically centers a sprite's painted rows in the symbol area.
  var first, last = -1
  for row, line in sprite:
    if line.strip(chars = {'.'}).len > 0:
      if first < 0: first = row
      last = row
  SymbolCenter - (first + last + 1) * SpriteScale div 2

proc drawSlash(image: Image, sprite: Sprite, top: int) =
  ## Draw a light mute slash across a sprite on its texel grid with a dark edge.
  let
    columns = sprite[0].len
    rows = sprite.len
    left = (Size - columns * SpriteScale) div 2
    outline = rgb("#141518")
    light = rgb("#f2f2f2")
  for pass in 0..1:
    for row in 0..<rows:
      let column = columns - 2 - row * (columns - 3) div (rows - 1)
      for offset in -2..1:
        let edge = offset in [-2, 1]
        if edge != (pass == 0): continue
        let x = column + offset
        if x notin 0..<columns: continue
        for dy in 0..<SpriteScale:
          for dx in 0..<SpriteScale:
            image[left + x * SpriteScale + dx, top + row * SpriteScale + dy] =
              if edge: outline else: light

proc drawSymbol(image: Image, sprite: Sprite, colors: Table[char, ColorRGBX], slashed = false) =
  ## Draw a large centered symbol, optionally crossed by a mute slash.
  let top = sprite.centeredTop()
  image.drawSprite(sprite, colors, top)
  if slashed: image.drawSlash(sprite, top)

proc generateDiscordIcons() =
  ## Generate Discord-menu artwork using the same pixel style as OBS.
  const
    Directory = OutputDirectory.parentDir() / "discord"
    Headphones = @[
      "....########....", "...#hhrrrrrr#...", "..#hrr####rrr#..", "..#rr#....#rr#..",
      "..#rr#....#rr#..", "..#rr#....#rr#..", ".##rr#....#rr##.", ".#rrr#....#rrr#.",
      ".#rrr#....#rrr#.", ".#rrr#....#rrr#.", ".#rrd#....#drr#.", ".#ddd#....#ddd#.",
      "..###......###..", "................", "................", "................"]
    Phone = @[
      "................", "..####..........", ".#hhrr#.........", ".#hrrr#.........",
      ".#rrrr#.........", "..#rr#..........", "..#rr#..........", "...#rr#.........",
      "....#rr#........", ".....#rr#.......", "......#rr####...", ".......#rhhrr#..",
      "........#hrrr#..", ".........#ddd#..", "..........###...", "................"]
    Video = @[
      "................", "................", "................", ".#########......",
      ".#hhrrrrrr#...#..", ".#hrrrrrrr#..##..", ".#rrrrrrrr#.###..", ".#rrrrrrrr####r#.",
      ".#rrrrrrrr###rr#.", ".#rrrrrrrr#.###..", ".#rrrrrrrd#..##..", ".#dddddddd#...#..",
      ".#########......", "................", "................", "................"]
  let
    green = palette("#0f2a0a", "#5fb83a", "#a6e67a", "#2f7a1c", [('s', "#c8cace")])
    red = palette("#2a0605", "#d42a1e", "#ff7a5c", "#8a130d", [('s', "#8e9094"), ('x', "#f2f2f2")])
    amber = palette("#2e1c04", "#f0a32a", "#ffe08a", "#b06a12", [('s', "#c8cace")])
    grey = palette("#1e1f21", "#6a6c70", "#84868a", "#4c4d50", [('e', "#2a2b2e"), ('s', "#84868a")])
    purple = palette("#1c2049", "#7289da", "#c0c9ff", "#404b87")
    steel = palette("#16181b", "#b4b8bf", "#eceef2", "#71757c", [('e', "#16181b")])
  createDir(Directory)
  for prefix in ["system", "discord"]:
    for (suffix, label, tone, mic, colors) in [
        ("live", "LIVE", GreenTone, MicSprite, green),
        ("muted", "MUTED", RedTone, MicMutedSprite, red),
        ("mixed", "MIXED", AmberTone, MicSprite, amber),
        ("deafened", "DEAF", RedTone, MicMutedSprite, red),
        ("unavailable", "N/A", GreyTone, MicSprite, grey)]:
      if (prefix == "system" and suffix == "deafened") or
          (prefix == "discord" and suffix == "mixed"): continue
      let image = newImage(Size, Size)
      image.fillStone(tone)
      if prefix == "discord": image.drawSprite(ChatSprite, purple, 9, 5)
      else: image.drawSprite(gearSprite(), steel, 7, 3)
      image.drawSprite(mic, colors, 10, 36)
      image.drawLabel(label, tone.labelColor())
      image.writeFile(Directory / (prefix & "-" & suffix & ".png"))
  for (name, label, tone, sprite, colors) in [
      ("menu-discord", "CHAT", PurpleTone, ChatSprite, purple),
      ("deafen-live", "HEAR", GreenTone, Headphones, green),
      ("deafen-muted", "DEAF", RedTone, Headphones, red),
      ("deafen-unavailable", "N/A", GreyTone, Headphones, grey),
      ("open-idle", "OPEN", GreyTone, ChatSprite, purple),
      ("open-running", "READY", GreenTone, ChatSprite, purple)]:
    let image = newImage(Size, Size)
    image.fillStone(tone)
    image.drawSymbol(sprite, colors, name == "deafen-muted")
    image.drawLabel(label, tone.labelColor())
    image.writeFile(Directory / (name & ".png"))
  for (prefix, sprite) in [("voice", Phone), ("video", Video)]:
    for (suffix, label, tone) in [("wait", "WAIT", GreyTone),
        ("ready", "READY", GreenTone), ("unavailable", "N/A", GreyTone)]:
      let image = newImage(Size, Size)
      image.fillStone(tone)
      image.drawSymbol(sprite, if tone == GreenTone: green else: steel)
      image.drawLabel(label, tone.labelColor())
      image.writeFile(Directory / (prefix & "-" & suffix & ".png"))
  render(Icon(label: "BACK", tone: PurpleTone, sprite: BackSprite,
    colors: palette("#1a1b1d", "#d9dbe0", "#ffffff", "#9a9ca0"))).writeFile(Directory / "back.png")

proc outlinedColors(sprite: Sprite): Sprite =
  ## Surround a multicolor sprite's painted cells with a one-cell dark outline.
  result = sprite
  for y, line in sprite:
    for x, symbol in line:
      if symbol != '.': continue
      for dy in -1..1:
        for dx in -1..1:
          let
            row = y + dy
            column = x + dx
          if row in 0..<sprite.len and column in 0..<line.len and sprite[row][column] != '.':
            result[y][x] = '#'

proc slackSprite(): Sprite =
  ## Build a four-color hash from crossing bars on the sprite grid.
  for row in 0..<16: result.add(repeat('.', 16))
  for (symbol, vertical, first) in [('g', false, 4), ('p', false, 10), ('b', true, 4), ('y', true, 10)]:
    for along in 2..13:
      for across in first..first + 1:
        if vertical: result[along][across] = symbol
        else: result[across][along] = symbol

proc drawSoftmaxGraph(image: Image) =
  ## Plot both outputs of softmax over logits (z, 0) as pixel-aligned curves on a dark panel.
  let
    left = (Size - GraphWidth) div 2
    top = SymbolCenter - GraphHeight div 2
    plotLeft = left + GraphInset
    plotRight = left + GraphWidth - 1 - GraphInset - 1
    plotTop = top + GraphInset
    plotBottom = top + GraphHeight - 1 - GraphInset
    axisX = (plotLeft + plotRight) div 2
    axisY = plotBottom + 1
    silver = rgb("#c3c8d0")
    curves = [(rgb("#ffb347"), false), (rgb("#4fe3ff"), true)]
  for y in top..<top + GraphHeight:
    for x in left..<left + GraphWidth:
      let edge = x in [left, left + GraphWidth - 1] or y in [top, top + GraphHeight - 1]
      image[x, y] = if edge: rgb("#0b0c0e") else: rgb("#142030")
  for x in plotLeft - 2..plotRight + 3: image[x, axisY] = silver
  for y in plotTop - 2..axisY: image[axisX, y] = silver
  for x in axisX - 2..axisX + 2:
    image[x, plotTop] = silver
    image[x, (plotTop + plotBottom) div 2] = silver
  for (color, first) in curves:
    var previous = -1
    for x in plotLeft..plotRight:
      let
        z = -GraphLogitLimit + 2 * GraphLogitLimit * float(x - plotLeft) / float(plotRight - plotLeft)
        share = exp(z) / (exp(z) + 1)
        p = if first: share else: 1 - share
        y = plotTop + int(round((1 - p) * float(plotBottom - 1 - plotTop)))
        span = if previous < 0: y..y else: min(previous, y)..max(previous, y)
      for row in span.a..span.b + 1:
        for column in x..x + 1:
          image[column, row] = color
      previous = y

proc generateWorkIcons() =
  ## Generate Work-menu launcher artwork using the same pixel style as OBS and Discord.
  const
    Directory = OutputDirectory.parentDir() / "work"
    Sword = @[
      "................", ".......hr.......", ".......hr.......", ".......hr.......",
      ".......hr.......", ".......hr.......", ".......hr.......", ".......hr.......",
      ".......hd.......", "..gggggggggggg..", "..kkkkkkkkkkkk..", ".......bb.......",
      ".......bb.......", "......gggg......", ".......kk.......", "................"]
    Crown = @[
      "................", "................", "................", ".h.....hh.....h.",
      ".hh...hrrh...hh.", ".rrr.hrrrrh.rrr.", ".rrrrrrrrrrrrrr.", ".rrrrrrjjrrrrrr.",
      ".rrrrrrrrrrrrrr.", ".rrrrrrrrrrrrrd.", ".kkkkkkkkkkkkkk.", ".hhhhhhhhhhhhhh.",
      ".dddddddddddddd.", "................", "................", "................"]
    Flask = @[
      "................", ".....hhhhhh.....", "......wwww......", "......wwww......",
      "......wwww......", ".....wwwwww.....", "....wwwwwwww....", "...wwwwwwwwww...",
      "...wllllllllw...", "..wllllllllllw..", "..wlhllllllllw..", "..wllllllllllw..",
      "..wddddddddddw..", "...wwwwwwwwww...", "................", "................"]
    Bolt = @[
      "................", ".........hhhh...", "........hrrr....", ".......hrrr.....",
      "......hrrr......", ".....hrrr.......", "....hrrrrrrrr...", "........rrrr....",
      ".......rrrr.....", "......rrrr......", ".....rrrd.......", "....rrd.........",
      "...rd...........", "................", "................", "................"]
    Gamepad = @[
      "................", "................", "................", "................",
      "...hhhhhhhhhh...", "..hrrrrrrrrrrr..", ".hrrkrrrrrrrarr.", ".rrkkkrrrrrarar.",
      ".rrrkrrrrrrrarr.", ".rrrrrrrrrrrrrr.", ".rrrrddddddrrrr.", ".rrrd......drrr.",
      "..dd........dd..", "................", "................", "................"]
    Server = @[
      "................", "..############..", "..#hhhhhhhhhh#..", "..#rrrrrrrrll#..",
      "..#dddddddddd#..", "..############..", "..#hhhhhhhhhh#..", "..#rrrrrrrrll#..",
      "..#dddddddddd#..", "..############..", "..#hhhhhhhhhh#..", "..#rrrrrrrrll#..",
      "..#dddddddddd#..", "..############..", "................", "................"]
    Dashboard = @[
      "................", ".##############.", ".#hhhhhhhhhhhh#.", ".#dddddddddddd#.",
      ".#rrrrrrrrrrrr#.", ".#rrrllrrrrrrr#.", ".#rrrllrrrrllr#.", ".#rrrllrrrrllr#.",
      ".#rllllrrllllr#.", ".#rllllrrllllr#.", ".#rrrrrrrrrrrr#.", ".##############.",
      ".......ss.......", ".....ssssss.....", "................", "................"]
  let
    steel = palette("#16181b", "#b4b8bf", "#eceef2", "#71757c",
      [('g', "#f0c040"), ('k', "#a8761a"), ('b', "#6b3a16")])
    gold = palette("#2e2404", "#f5d332", "#fff3a0", "#b8901a", [('k', "#d9a520"), ('j', "#d42a1e")])
    slack = palette("#16181b", "#d9dbe0", "#ffffff", "#9a9ca0",
      [('b', "#36c5f0"), ('g', "#2eb67d"), ('y', "#ecb22e"), ('p', "#e01e5a")])
    glass = palette("#16181b", "#c8d6e0", "#ffffff", "#2f8a4a", [('w', "#a9bccb"), ('l', "#5fe08a")])
    bolt = palette("#2e1c04", "#ffd84a", "#fff3a0", "#d08a12")
    pad = palette("#1c2049", "#8a7bd9", "#c4baff", "#4e4290", [('k', "#1e1a3a"), ('a', "#ff6a6a")])
    rack = palette("#16181b", "#aab1bc", "#e8edf3", "#697382", [('l', "#6ee17a")])
    dashboard = palette("#122138", "#35639b", "#91c8ee", "#203b61", [('l', "#85d46c"), ('s', "#b4b8bf")])
  createDir(Directory)
  for (name, label, tone, sprite, colors) in [
      ("wow-classic", @["WOW", "VANILLA"], GreenTone, Sword, steel),
      ("wow-nim", @["WOW", "NIM"], GreenTone, Crown, gold),
      ("slack", @["SLACK"], GreenTone, slackSprite(), slack),
      ("autoresearch", @["LAB"], GreenTone, Flask, glass),
      ("xp-prod", @["PROD"], GreenTone, Bolt, bolt),
      ("xp-staging", @["STAGE"], AmberTone, Bolt, bolt),
      ("next-games", @["NEXT"], AmberTone, Gamepad, pad),
      ("wow-server", @["START"], GreenTone, Server, rack),
      ("wow-dashboard", @["REALM"], GreenTone, Dashboard, dashboard)]:
    for line in sprite:
      doAssert line.len == 16, name & " sprite rows must be 16 cells wide."
    let image = newImage(Size, Size)
    image.fillStone(tone)
    image.drawSymbol(outlinedColors(sprite), colors)
    if label.len == 1: image.drawLabel(label[0], tone.labelColor())
    else: image.drawCompactLabel(label, tone.labelColor())
    image.writeFile(Directory / (name & ".png"))
  let discord = newImage(Size, Size)
  discord.fillStone(GreenTone)
  discord.drawSymbol(ChatSprite, palette("#1c2049", "#7289da", "#c0c9ff", "#404b87"))
  discord.drawCompactLabel(["DISCORD"], GreenTone.labelColor())
  discord.writeFile(Directory / "discord.png")
  let softmax = newImage(Size, Size)
  softmax.fillStone(PurpleTone)
  softmax.drawSoftmaxGraph()
  softmax.drawLabel("SOFT", PurpleTone.labelColor())
  softmax.writeFile(Directory / "menu-work.png")

proc generateNavigationIcons() =
  ## Generate the shared Home face that opens the main Deck menu from the root prefix.
  const Directory = OutputDirectory.parentDir() / "navigation"
  createDir(Directory)
  render(Icon(label: "HOME", tone: PurpleTone, sprite: HomeSprite,
    colors: palette("#1a1b1d", "#d9dbe0", "#ffffff", "#9a9ca0"))).writeFile(Directory / "home.png")

proc demoSprite(firefox: bool): Sprite =
  ## Draw a recognizable grass block or orange fox circling a blue browser globe.
  for y in 0..<16:
    var row = repeat('.', 16)
    for x in 0..<16:
      if firefox:
        let
          dx = x.float - 7.5
          dy = y.float - 7.5
          distance = sqrt(dx * dx + dy * dy)
        if distance < 6: row[x] = if (x + y) mod 5 == 0: 'h' else: 'g'
        if distance >= 4.5 and distance < 7 and (y >= 8 or x <= 4):
          row[x] = if y > 11: 'd' else: 'r'
        if (y in 2..4 and x in 3..5) or (y in 3..5 and x in 9..11): row[x] = 'r'
        if y in 5..7 and x in 5..11: row[x] = if y == 5: 'h' else: 'r'
      elif x in 2..13 and y in 2..13:
        if y <= 5 or (y == 6 and x mod 3 != 0):
          row[x] = if (x + y) mod 4 == 0: 'h' else: 'g'
        else:
          row[x] = if (x * 3 + y) mod 5 == 0: 'd' else: 'r'
    result.add(row)

proc generateObsSetupIcons() =
  ## Generate setup selectors and dedicated Firefox window actions using whole-pixel art.
  let
    grass = palette("#1c190e", "#805334", "#91d759", "#563b26", [('g', "#579b39")])
    fox = palette("#211527", "#fa8425", "#ffd077", "#ce4a30", [('g', "#6553c6")])
  for (name, labels, isFirefox, colors) in [
      ("project-minecraft", @["MINE", "CRAFT"], false, grass),
      ("project-firefox", @["FIREFOX"], true, fox)]:
    for (suffix, tone, selected) in [("", AmberTone, false), ("-active", GreenTone, true),
        ("-unavailable", GreyTone, false)]:
      let image = newImage(Size, Size)
      image.fillStone(tone)
      image.drawSymbol(outlinedColors(demoSprite(isFirefox)), colors)
      image.drawCompactLabel(labels, tone.labelColor())
      if selected:
        for (x, y) in [(0, 2), (1, 3), (2, 4), (3, 3), (4, 2), (5, 1), (6, 0)]:
          for dy in 0..1:
            for dx in 0..1: image[48 + x * 2 + dx, 30 + y * 2 + dy] = rgb("#d6ffce")
      image.writeFile(OutputDirectory / (name & suffix & ".png"))
  for (name, label, tone) in [("firefox-launch", "OPEN", GreenTone),
      ("firefox-1080-needed", "1080", AmberTone), ("firefox-1080", "1080", GreenTone)]:
    render(Icon(label: label, tone: tone, sprite: outlinedColors(demoSprite(true)), colors: fox)).writeFile(
      OutputDirectory / (name & ".png"))
  let
    wowColors = palette("#281c16", "#d7b65c", "#fff1b6", "#775629", [('g', "#447ac1")])
    wowSprite = @[
      "................", "...##########...", "..#gggggggggg#..", ".#ggrrrrrrrrgg#.",
      ".#grhrrrrrrhrg#.", ".#grhrrrrrrhrg#.", ".#grhrrrrrrhrg#.", ".#grhrrhhrrhrg#.",
      ".#grhrhrrhrhrg#.", ".#grhhrrrrhhrg#.", ".#grhrrrrrrhrg#.", ".#ggrrrrrrrrgg#.",
      "..#gggggggggg#..", "...##########...", "................", "................"]
  for (suffix, tone) in [("", AmberTone), ("-active", GreenTone), ("-unavailable", GreyTone)]:
    let image = newImage(Size, Size)
    image.fillStone(tone)
    image.drawSymbol(wowSprite, wowColors)
    image.drawCompactLabel(["WOW"], tone.labelColor())
    if suffix == "-active":
      for (x, y) in [(0, 2), (1, 3), (2, 4), (3, 3), (4, 2), (5, 1), (6, 0)]:
        for dy in 0..1:
          for dx in 0..1: image[48 + x * 2 + dx, 30 + y * 2 + dy] = rgb("#d6ffce")
    image.writeFile(OutputDirectory / ("project-wow" & suffix & ".png"))
  for (name, label, sprite, colors) in [
      ("minecraft", "MINE", outlinedColors(demoSprite(false)), grass),
      ("firefox", "FIREFOX", outlinedColors(demoSprite(true)), fox),
      ("wow", "WOW", wowSprite, wowColors)]:
    for (suffix, tone) in [("", GreenTone), ("-needed", AmberTone), ("-unavailable", GreyTone)]:
      let image = newImage(Size, Size)
      image.fillStone(tone)
      image.drawSymbol(sprite, colors)
      image.drawCompactLabel([label, "1080"], tone.labelColor())
      image.writeFile(OutputDirectory / ("setup-" & name & "-1080" & suffix & ".png"))
  var windows: Sprite
  for y in 0..<16:
    var row = repeat('.', 16)
    for x in 0..<16:
      if x in 1..11 and y in 1..10: row[x] = if y == 1 or y == 3 or x == 1 or x == 11: '#' else: 'd'
      if x in 4..14 and y in 5..14: row[x] = if y == 5 or y == 7 or y == 14 or x == 4 or x == 14: '#' else: 'r'
    windows.add(row)
  render(Icon(label: "SETUP", tone: PurpleTone, sprite: windows,
    colors: palette("#c8bdff", "#7564b5", "#eee8ff", "#443364"))).writeFile(
      OutputDirectory / "menu-setups.png")

proc drawObsMark(image: Image, compact = false, left = -1) =
  ## Draw a two-color OBS Studio triskelion with crisp native pixels, retaining the small curved arms.
  const
    Large = @[
      ".............hhhhhh.............", "..........hhhhhhhhhhhh..........",
      "........hhhrrrrrrrrrrhhh........", ".......hhrrrrrrrrrrrrrrhhh......",
      ".....hhrrrhrrrrrrrrrrrrrrhh.....", "....hhrrrhrrrrrrrrrrrrrrrrhh....",
      "....hrrrrhrrrrrrrrrrrrrrrrrhh...", "...hrrrrhhrrrrrrrrrrrrrrrrrrh...",
      "..hhrrrrhhrrrrrrrrrrrrrrrrrrhh..", "..hrrrrrhhrrrrrrrrrrrrrrrrrrrh..",
      ".hhrrrrrhhrrrrrrrrrrrrrrrrrrrhh.", ".hrrrrrrhhhrrrrrrrrrrhhhrrrrrrh.",
      ".hrrrrrrhhhhrrrrrrrrhhhhhhrrrrh.", "hhrrrrrrrhhhhrrrrrrhhhhhhhhrrrhh",
      "hhrrrrrrrrrrhhhhhhhhrrrrrrhhrrhh", "hhrrrrrrrrrrrrhhhhrrrrrrrrrhrrhh",
      "hhrrrrrrrrrrrrhhhhrrrrrrrrrrhrhh", "hhrrrrrrrrrrrrrhhrrrrrrrrrrrrrhh",
      "hhrrrrrrrrrrrrrhhrrrrrrrrrrrrrhh", ".hrrrrrrrrrrrrrhhrrrrrrrrrrrrrh.",
      ".hrrrrrrrrrrrrrhhrrrrrrrrrrrrrh.", ".hhrrrrrrrrrrrrhhrrrrrrrrrrrrhh.",
      "..hrrrrrrrrrrrrhhrrrrrrrrrrrrh..", "..hhrrrrrrrrrrhhhrrrrrrrrrrrhh..",
      "...hrrrrrrrrrhhhrrrrrrrrrrrrh...", "...hhrrrrrrhhhhrrrrrrrrrrrrhh...",
      "....hhrrrhhhhrrrrrrrrrrrrrhh....", ".....hhrrrrrrrrrrrrrrrrrrhh.....",
      "......hhhrrrrrrrrrrrrrrhhh......", "........hhhrrrrrrrrrrhhh........",
      "..........hhhhhhhhhhhh..........", ".............hhhhhh............."]
    Small = @[
      ".........hhhhhh.........", ".......hhhrrrrhhh.......",
      ".....hhrrrrrrrrrrhh.....", "....hhrhrrrrrrrrrrhh....",
      "...hrrrhrrrrrrrrrrrrh...", "..hhrrhrrrrrrrrrrrrrhh..",
      "..hrrrhrrrrrrrrrrrrrrh..", ".hrrrrhhrrrrrrrrrrrrrrh.",
      ".hrrrrhhrrrrrrrrhhrrrrh.", "hhrrrrhhhrrrrrrhhhhhrrhh",
      "hrrrrrrrhhhrrhhhrrhhhrrh", "hrrrrrrrrrhhhhrrrrrrhrrh",
      "hrrrrrrrrrrhhrrrrrrrrrrh", "hrrrrrrrrrrhhrrrrrrrrrrh",
      "hhrrrrrrrrrhhrrrrrrrrrhh", ".hrrrrrrrrrhhrrrrrrrrrh.",
      ".hrrrrrrrrrhhrrrrrrrrrh.", "..hrrrrrrrrhhrrrrrrrrh..",
      "..hhrrrrrrhhrrrrrrrrhh..", "...hrrrhhhhrrrrrrrrrh...",
      "....hhrrrrrrrrrrrrhh....", ".....hhrrrrrrrrrrhh.....",
      ".......hhhrrrrhhh.......", ".........hhhhhh........."]
  let
    sprite = if compact: Small else: Large
    colors = {'r': rgb("#15161a"), 'h': rgb("#f1f2f5")}.toTable
    start = if left < 0: (Size - sprite[0].len) div 2 else: left
    top = SymbolCenter - sprite.len div 2
  for y, row in sprite:
    doAssert row.len == sprite[0].len
    for x, symbol in row:
      if symbol != '.': image[start + x, top + y] = colors[symbol]

proc drawSetupApp(image: Image, name: string) =
  ## Retain the existing app glyph while moving it left to make room for the OBS badge.
  const GlyphCells = 16
  let
    source = readImage(OutputDirectory / ("project-" & name & ".png"))
    background = newImage(Size, Size)
    start = (Size - GlyphCells * SpriteScale) div 2
  background.fillStone(AmberTone)
  for y in Border..<LabelBandTop:
    for x in start..<start + GlyphCells * SpriteScale:
      if source[x, y] != background[x, y]: image[Border + x - start, y] = source[x, y]

proc generateObsIdentityIcons() =
  ## Give OBS launch and setup keys a shared OBS mark while leaving app-only resize icons alone.
  const Directory = OutputDirectory.parentDir() / "workflow"
  createDir(Directory)
  for (suffix, tone) in [("", GreenTone), ("-running", GreenTone), ("-unavailable", GreyTone)]:
    let image = newImage(Size, Size)
    image.fillStone(tone)
    image.drawObsMark()
    image.drawCompactLabel(["OPEN", "OBS"], tone.labelColor())
    image.writeFile(Directory / ("open-obs" & suffix & ".png"))
  for (name, label) in [("minecraft", "MINE"), ("wow", "WOW"), ("firefox", "FIREFOX")]:
    for (suffix, tone) in [("", AmberTone), ("-active", GreenTone), ("-unavailable", GreyTone)]:
      let image = newImage(Size, Size)
      image.fillStone(tone)
      image.drawSetupApp(name)
      image.drawObsMark(compact = true, left = 44)
      for (x, y) in [(0, 1), (1, 0), (1, 1), (1, 2), (2, 1)]:
        for dy in 0..<SpriteScale:
          for dx in 0..<SpriteScale:
            image[38 + x * SpriteScale + dx, 21 + y * SpriteScale + dy] = rgb("#e2e4eb")
      if suffix == "-active":
        for (x, y) in [(0, 1), (1, 2), (2, 1), (3, 0)]:
          for dy in 0..<SpriteScale:
            for dx in 0..<SpriteScale:
              image[58 + x * SpriteScale + dx, 36 + y * SpriteScale + dy] = rgb("#d6ffce")
      image.drawCompactLabel([label, "SETUP"], tone.labelColor())
      image.writeFile(Directory / ("setup-" & name & suffix & ".png"))

proc generateWorkflowIcons() =
  ## Distinguish temporary navigation, application launch, and recording-setup actions with explicit labels.
  const Directory = OutputDirectory.parentDir() / "workflow"
  let
    neutral = palette("#1a1b1d", "#d9dbe0", "#ffffff", "#9a9ca0")
    camera = palette("#152113", "#73b84d", "#c4ee9e", "#345b2d", [('l', "#c5e99b")])
    chat = palette("#1c2049", "#7289da", "#c0c9ff", "#404b87")
  createDir(Directory)
  for (name, label, sprite, colors) in [
      ("menu-home", @["HOME"], HomeSprite, neutral),
      ("menu-obs", @["OBS", "MENU"], CameraSprite, camera),
      ("menu-discord", @["DISCORD", "MENU"], ChatSprite, chat)]:
    let image = newImage(Size, Size)
    image.fillStone(PurpleTone)
    image.drawSymbol(sprite, colors)
    image.drawCompactLabel(label, PurpleTone.labelColor())
    image.writeFile(Directory / (name & ".png"))
  let work = newImage(Size, Size)
  work.fillStone(PurpleTone)
  work.drawSoftmaxGraph()
  work.drawCompactLabel(["SOFTMAX", "MENU"], PurpleTone.labelColor())
  work.writeFile(Directory / "menu-work.png")
  for opened in [false, true]:
    let image = newImage(Size, Size)
    image.fillStone(PurpleTone)
    let ink = rgb(if opened: "#fff0ff" else: "#d8ccff")
    for y in 0..<26:
      for x in 0..<32:
        let marked = if opened:
          abs(x - y - 3) <= 2 or abs((31 - x) - y - 3) <= 2
        else: y in 2..5 or y in 11..14 or y in 20..23
        if marked: image[20 + x, 12 + y] = ink
    if opened: image.drawCompactLabel(["MENU", "OPEN"], ink)
    else: image.drawCompactLabel(["MENU"], ink)
    image.writeFile(Directory / (if opened: "menu-open.png" else: "menu.png"))
  generateObsIdentityIcons()

proc generateSpotifyIcons() =
  ## Generate original music controls using existing stone frames and whole-pixel lettering.
  const Directory = OutputDirectory.parentDir() / "spotify"
  createDir(Directory)
  for (name, label, tone) in [
      ("menu", @["SPOTIFY", "MENU"], PurpleTone),
      ("here", @["THIS PC", "PLAY"], GreenTone),
      ("zero", @["0", "LOW ROAR"], GreenTone),
      ("low-roar", @["LOW ROAR", "LOW ROAR"], GreenTone),
      ("ambient", @["AMBIENT"], GreenTone),
      ("play-pause", @["PLAY", "PAUSE"], GreenTone),
      ("repeat", @["REPEAT"], GreenTone),
      ("shuffle", @["SHUFFLE"], GreenTone)]:
    let image = newImage(Size, Size)
    image.fillStone(tone)
    if name in ["zero", "low-roar"]:
      let cover = readImage(Directory / "covers" / (name & ".jpg")).resize(32, 32)
      for y in 0..<32:
        for x in 0..<32:
          for dy in 0..1:
            for dx in 0..1: image[Border + x * 2 + dx, Border + y * 2 + dy] = cover[x, y]
      for y in LabelBandTop..<Size - Border:
        for x in Border..<Size - Border: image[x, y] = rgb("#151a20")
    elif name == "here":
      let ink = rgb("#ccecb7")
      for y in 11..34:
        for x in 15..56:
          if y in 11..13 or y in 32..34 or x in 15..17 or x in 54..56:
            image[x, y] = ink
      for y in 35..39:
        for x in 33..38: image[x, y] = ink
      for y in 40..42:
        for x in 25..46: image[x, y] = ink
    elif name == "play-pause":
      let ink = rgb("#ccecb7")
      for row in 0..22:
        let half = 11 - abs(row - 11)
        for dx in 0..(half * 3 div 2):
          image[15 + dx, 15 + row] = ink
      for y in 15..37:
        for x in 41..45: image[x, y] = ink
        for x in 50..54: image[x, y] = ink
    elif name == "repeat":
      let ink = rgb("#a9e278")
      for x in 18..51:
        for dy in 0..2: image[x, 16 + dy] = ink
      for y in 16..26:
        for dx in 0..2: image[18 + dx, y] = ink
      for i in 0..5:
        for dy in 0..1:
          image[47 + i, 12 + i + dy] = ink
          image[52 - i, 17 + i + dy] = ink
      for x in 20..53:
        for dy in 0..2: image[x, 34 + dy] = ink
      for y in 26..36:
        for dx in 0..2: image[51 + dx, y] = ink
      for i in 0..5:
        for dy in 0..1:
          image[24 - i, 30 + i + dy] = ink
          image[19 + i, 35 + i + dy] = ink
    elif name == "shuffle":
      let
        ink = rgb("#a9e278")
        accent = rgb("#dcecff")
      for x in 15..54:
        let
          t = clamp((float(x) - 24.0) / 20.0, 0.0, 1.0)
          y1 = int(round(18.0 + t * 18.0))
          y2 = int(round(36.0 - t * 18.0))
        for dy in 0..2:
          image[x, y1 + dy] = accent
          image[x, y2 + dy] = ink
      for i in 0..4:
        for dy in 0..1:
          image[50 + i, 14 + i + dy] = ink
          image[54 - i, 19 + i + dy] = ink
          image[50 + i, 32 + i + dy] = accent
          image[54 - i, 37 + i + dy] = accent
    else:
      let
        green = rgb(if name == "low-roar": "#f1d19e" else: "#a9e278")
        dark = rgb("#17251a")
      for y in 9..42:
        for x in 19..52:
          let radius = (x - 36) * (x - 36) + (y - 26) * (y - 26)
          if radius <= 16 * 16:
            image[x, y] = if radius <= 4 * 4 or radius in 10 * 10..11 * 11: dark else: green
      if name == "ambient":
        for x in 14..57:
          let y = 25 + int(round(sin(float(x - 14) / 5) * 6))
          for dy in 0..2: image[x, y + dy] = rgb("#dcecff")
    if name in ["zero", "low-roar"]:
      image.drawCompactLabel([label[0], ""], rgb("#f0f2f4"))
      image.drawCompactLabel(["", label[1]], rgb("#abb2bd"))
    else:
      image.drawCompactLabel(label, tone.labelColor())
    image.writeFile(Directory / (name & ".png"))

proc generateDecompboundIcon() =
  ## Draw an original sunset suburb beneath a psychic planet on a chunky two-pixel grid.
  const
    Directory = OutputDirectory.parentDir() / "games"
    SceneWidth = 32
    SceneHeight = 20
    Scale = 2
    Sky = ["#302642", "#51334e", "#8e475c", "#c76568", "#e49778"]
  let image = newImage(Size, Size)
  image.fillStone(GreenTone)
  proc dot(x, y: int, color: string) =
    ## Paint one bounded logical pixel without interpolation.
    if x < 0 or x >= SceneWidth or y < 0 or y >= SceneHeight: return
    for dy in 0..<Scale:
      for dx in 0..<Scale: image[Border+x*Scale+dx, Border+y*Scale+dy] = rgb(color)
  proc paintRect(x, y, width, height: int, color: string) =
    ## Paint a small rectangular pixel-art feature.
    for row in y..<y+height:
      for column in x..<x+width: dot(column, row, color)
  for y in 0..<SceneHeight:
    for x in 0..<SceneWidth:
      let horizon = 14 + (x div 5) mod 2
      dot(x, y, if y >= horizon:
        (if (x+y) mod 7 == 0: "#afbd79" else: "#65866b")
        else: Sky[min(y div 3, Sky.high)])
  for (x, y) in [(15, 2), (29, 1), (2, 5)]:
    dot(x, y, "#fff4b4")
    if x == 15:
      dot(x-1, y, "#d89d91")
      dot(x+1, y, "#d89d91")
      dot(x, y-1, "#d89d91")
      dot(x, y+1, "#d89d91")
  for step in 0..90:
    let angle = float(step)*2*PI/90
    dot(23+int(round(cos(angle)*8)), 7+int(round(sin(angle)*2-cos(angle)*2)), "#f88cb1")
  for y in 1..13:
    for x in 17..29:
      let radius = (x-23)*(x-23)+(y-7)*(y-7)
      if radius <= 30:
        dot(x, y, if radius >= 21: "#5a314d" elif x+y < 29: "#ffe9a1" else: "#f6b36c")
  for step in 0..70:
    let
      angle = float(step)*0.14
      radius = 4.0 - float(step)*3.5/70
    dot(23+int(round(cos(angle)*radius)), 7+int(round(sin(angle)*radius)), "#ae466f")
  for step in 0..45:
    let angle = float(step)*PI/45
    dot(23+int(round(cos(angle)*8)), 7+int(round(sin(angle)*2-cos(angle)*2)), "#ffe8bd")
  paintRect(4, 13, 9, 6, "#332d45")
  paintRect(5, 13, 7, 5, "#f6d69e")
  for row in 0..5:
    for x in 8-row..8+row: dot(x, 8+row, "#503044")
  for row in 1..4:
    for x in 8-row..8+row: dot(x, 8+row, if row < 3: "#f18c78" else: "#c95664")
  paintRect(5, 14, 3, 2, "#89516b")
  paintRect(6, 14, 1, 2, "#fff1b0")
  paintRect(10, 15, 1, 3, "#6d5461")
  paintRect(9, 19, 4, 1, "#e8bb80")
  paintRect(17, 15, 3, 1, "#f5d58d")
  paintRect(18, 16, 1, 1, "#e9aa88")
  paintRect(17, 17, 2, 2, "#5e3b70")
  dot(17, 19, "#352a46")
  dot(19, 19, "#352a46")
  image.drawCompactLabel(["DECOMP", "BOUND"], GreenTone.labelColor())
  createDir(Directory)
  image.writeFile(Directory / "decompbound.png")

proc generateGamesIcons() =
  ## Render original game symbols and integer-grid labels without importing game artwork.
  const
    Directory = OutputDirectory.parentDir() / "games"
    Controller = @[
      "................", "....########....", "..##rrrrrrrr##..", ".#rrrrrrrrrrrr#.",
      ".#rr##rrrrhrrr#.", ".#rr##rrrhhrrr#.", ".#######rrrrrr#.", ".#rr##rrrhrrrh#.",
      ".#rrrrrrrrhrhr#.", ".#rrrrrrrrrhrr#.", ".#rrr######rrr#.", ".#rr#......#rr#.",
      "..##........##..", "................", "................", "................"]
    Crystal = @[
      ".......##.......", "......#hh#......", ".....#hrrr#.....", "....#hhrrrr#....",
      "...#hhhrrrrd#...", "..#hhhhrrrddd#..", ".#hhhhrrrrdddd#.", ".#hhhrrrrrdddd#.",
      "..#hhrrrrdddd#..", "...#hrrrddd#....", "....#rrddd#.....", ".....#rdd#......",
      "......#d#.......", ".......#........", "................", "................"]
    GrassBlock = @[
      "................", ".......hh.......", ".....hhhhhh.....", "...hhhhhhhhhh...",
      ".hhhhhhhhhhhhhh.", ".drrhhhhhhhhrrd.", ".drrrrhhhhrrrrd.", ".drrrrrrrrrrrrd.",
      ".drrdrrrrrrdrrd.", ".drrrrdrrdrrrrd.", "..drrrrrrrrrrd..", "....drrrrrrd....",
      "......drrd......", ".......dd.......", "................", "................"]
  createDir(Directory)
  let entries = [
    ("menu", @["GAMES"], PurpleTone, Controller, palette("#152137", "#7884c4", "#e3e8ff", "#3b416b")),
    ("ffxiv", @["FFXIV"], GreenTone, Crystal, palette("#122634", "#58b9de", "#b8eeff", "#286f9f")),
    ("mono-retro", @["MONO", "RETRO"], GreenTone, Controller, palette("#332613", "#d5a75b", "#fff1c4", "#7b5131")),
    ("minecraft", @["MINE", "CRAFT"], GreenTone, GrassBlock, palette("#342819", "#a26943", "#8ed15e", "#644129")),
    ("back", @["BACK"], PurpleTone, BackSprite, palette("#1c2034", "#c8bdff", "#eee8ff", "#7564b5"))]
  for (name, label, tone, sprite, colors) in entries:
    for row in sprite: doAssert row.len == 16, name & " sprite has an invalid row."
    let image = newImage(Size, Size)
    image.fillStone(tone)
    image.drawSymbol(sprite, colors)
    image.drawCompactLabel(label, tone.labelColor())
    image.writeFile(Directory / (name & ".png"))
  generateDecompboundIcon()

proc generateMinecraftIcons() =
  ## Render pixel-art icons for the Minecraft submenu and all Prism Launcher instances.
  const
    Directory = OutputDirectory.parentDir() / "minecraft"
    GrassBlock = @[
      "................", ".......hh.......", ".....hhhhhh.....", "...hhhhhhhhhh...",
      ".hhhhhhhhhhhhhh.", ".drrhhhhhhhhrrd.", ".drrrrhhhhrrrrd.", ".drrrrrrrrrrrrd.",
      ".drrdrrrrrrdrrd.", ".drrrrdrrdrrrrd.", "..drrrrrrrrrrd..", "....drrrrrrd....",
      "......drrd......", ".......dd.......", "................", "................"]
    VrGoggles = @[
      "................", "................", "..############..", ".#rrrrrrrrrrrr#.",
      ".#rhhhhhhhhhhr#.", ".#rhddddddddhr#.", ".#rhddhhhhddhr#.", ".#rhddddddddhr#.",
      ".#rhhhhhhhhhhr#.", ".#rrrr####rrrr#.", "..####....####..", "................",
      "................", "................", "................", "................"]
    PrismCrystal = @[
      ".......##.......", "......#hh#......", ".....#hrrh#.....", "....#hhrrdd#....",
      "...#hhhrrddd#...", "..#hhhhrrdddd#..", ".#hhhhrrrrdddd#.", ".#hhhrrrrrdddd#.",
      "..#hhrrrrdddd#..", "...#hrrrdddd#...", "....#rrdddd#....", ".....#rddd#.....",
      "......#dd#......", ".......##.......", "................", "................"]
    Pickaxe = @[
      "................", ".....######.....", "...##hhhhhh##...", "..#hhrrrrrrhh#..",
      "..#r#....##hr#..", "...#......#dr#..", ".........#dd#...", "........#dd#....",
      ".......#dd#.....", "......#dd#......", ".....#dd#.......", "....#dd#........",
      "...#dd#.........", "..#dd#..........", "..###...........", "................"]
  createDir(Directory)
  let entries = [
    ("menu", @["MINE", "CRAFT"], PurpleTone, GrassBlock, palette("#342819", "#a26943", "#8ed15e", "#644129")),
    ("wayfolk-vr", @["WAYFOLK", "VR"], GreenTone, VrGoggles, palette("#0f242c", "#50c4d4", "#a4f5ec", "#1f6a7d")),
    ("wayfolk-flat", @["WAYFOLK", "FLAT"], GreenTone, GrassBlock, palette("#342819", "#a26943", "#8ed15e", "#644129")),
    ("wayfolk-dev", @["WAYFOLK", "DEV"], AmberTone, Pickaxe, palette("#2b1c0e", "#d89a44", "#ffe08a", "#7c4e1f")),
    ("wayfolk-26-4", @["WAYFOLK", "26.4"], GreenTone, GrassBlock, palette("#1c2b2c", "#5d9c8e", "#8ee8d0", "#35615c")),
    ("vanilla", @["VANILLA", "1.20"], GreenTone, GrassBlock, palette("#2c2418", "#9d724c", "#7ec458", "#5f432b")),
    ("monopack", @["MONO", "PACK 26"], GreenTone, PrismCrystal, palette("#1e2036", "#7a86d6", "#d8e0ff", "#444c8c")),
    ("work", @["WORK", "1.21.8"], AmberTone, Pickaxe, palette("#23252c", "#8e96a6", "#dce2ee", "#525866")),
    ("prism", @["OPEN", "PRISM"], PurpleTone, PrismCrystal, palette("#261536", "#a86cd8", "#f0d4ff", "#633890"))
  ]
  for (name, label, tone, sprite, colors) in entries:
    for row in sprite: doAssert row.len == 16, name & " sprite has an invalid row."
    let image = newImage(Size, Size)
    image.fillStone(tone)
    image.drawSymbol(sprite, colors)
    image.drawCompactLabel(label, tone.labelColor())
    image.writeFile(Directory / (name & ".png"))

proc main() =
  ## Regenerate the committed key faces without network access or system fonts.
  createDir(OutputDirectory)
  if commandLineParams() == @["--obs-identity-only"]:
    generateObsIdentityIcons()
    return
  if commandLineParams() == @["--decompbound-only"]:
    generateDecompboundIcon()
    return
  if commandLineParams() == @["--games-only"]:
    generateGamesIcons()
    return
  if commandLineParams() == @["--minecraft-only"]:
    generateMinecraftIcons()
    return
  if commandLineParams() == @["--spotify-only"]:
    generateSpotifyIcons()
    return
  if commandLineParams() == @["--workflow-only"]:
    generateWorkflowIcons()
    return
  if commandLineParams() == @["--setups-only"]:
    generateObsSetupIcons()
    return
  for icon in icons():
    for line in icon.sprite:
      doAssert line.len == icon.sprite[0].len, icon.name & " sprite rows differ in width."
    icon.render().writeFile(OutputDirectory / (icon.name & ".png"))
  generateDiscordIcons()
  generateWorkIcons()
  generateNavigationIcons()
  generateObsSetupIcons()
  generateWorkflowIcons()
  generateSpotifyIcons()
  generateGamesIcons()
  generateMinecraftIcons()

when isMainModule:
  main()
