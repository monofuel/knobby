## Pure-Nim 72x72 pixel-art Stream Deck button renderer matching Knobby's beveled
## stone-tile visual style (frames, textured stone panels, pixel sprites, and drop-shadow pixel text).

import
  std/[os, osproc, streams, strutils, tables]

type
  Rgb* = object
    r*, g*, b*: uint8

  ButtonTheme* = object
    border*: Rgb
    hi*: Rgb
    lo*: Rgb
    divider*: Rgb
    text*: Rgb
    shadow*: Rgb
    dimTop*: bool

  PixelCanvas* = object
    pixels*: array[72 * 72, Rgb]

const
  CanvasSize* = 72
  OutlineCol* = Rgb(r: 0x11, g: 0x12, b: 0x14)

  StoneTopBright: array[4, Rgb] = [
    Rgb(r: 0x55, g: 0x56, b: 0x5a),
    Rgb(r: 0x5a, g: 0x5b, b: 0x5e),
    Rgb(r: 0x63, g: 0x64, b: 0x67),
    Rgb(r: 0x6b, g: 0x6c, b: 0x6f)
  ]
  StoneTopDim: array[4, Rgb] = [
    Rgb(r: 0x38, g: 0x39, b: 0x3b),
    Rgb(r: 0x3c, g: 0x3d, b: 0x40),
    Rgb(r: 0x43, g: 0x44, b: 0x47),
    Rgb(r: 0x47, g: 0x48, b: 0x4b)
  ]
  StoneBotDark: array[4, Rgb] = [
    Rgb(r: 0x23, g: 0x24, b: 0x27),
    Rgb(r: 0x26, g: 0x27, b: 0x2a),
    Rgb(r: 0x2b, g: 0x2c, b: 0x2f),
    Rgb(r: 0x2f, g: 0x30, b: 0x33)
  ]

  ThemeMenu* = ButtonTheme(
    border: Rgb(r: 0x7a, g: 0x3f, b: 0xb8),
    hi: Rgb(r: 0xaa, g: 0x6f, b: 0xe8),
    lo: Rgb(r: 0x42, g: 0x07, b: 0x80),
    divider: Rgb(r: 0x2a, g: 0x00, b: 0x68),
    text: Rgb(r: 0xdc, g: 0xb4, b: 0xff),
    shadow: Rgb(r: 0x46, g: 0x1e, b: 0x69),
    dimTop: false
  )
  ThemeGreen* = ButtonTheme(
    border: Rgb(r: 0x4c, g: 0x8a, b: 0x2a),
    hi: Rgb(r: 0x7c, g: 0xba, b: 0x5a),
    lo: Rgb(r: 0x14, g: 0x52, b: 0x00),
    divider: Rgb(r: 0x00, g: 0x3a, b: 0x00),
    text: Rgb(r: 0xb6, g: 0xf0, b: 0x8e),
    shadow: Rgb(r: 0x20, g: 0x5a, b: 0x00),
    dimTop: false
  )
  ThemeAmber* = ButtonTheme(
    border: Rgb(r: 0xd9, g: 0x90, b: 0x1f),
    hi: Rgb(r: 0xff, g: 0xc0, b: 0x4f),
    lo: Rgb(r: 0xa1, g: 0x58, b: 0x00),
    divider: Rgb(r: 0x89, g: 0x40, b: 0x00),
    text: Rgb(r: 0xff, g: 0xd3, b: 0x6a),
    shadow: Rgb(r: 0x69, g: 0x3d, b: 0x00),
    dimTop: false
  )
  ThemeRed* = ButtonTheme(
    border: Rgb(r: 0xb3, g: 0x26, b: 0x1e),
    hi: Rgb(r: 0xe3, g: 0x56, b: 0x4e),
    lo: Rgb(r: 0x7b, g: 0x00, b: 0x00),
    divider: Rgb(r: 0x63, g: 0x00, b: 0x00),
    text: Rgb(r: 0xff, g: 0x8a, b: 0x78),
    shadow: Rgb(r: 0x69, g: 0x00, b: 0x00),
    dimTop: false
  )
  ThemeSlate* = ButtonTheme(
    border: Rgb(r: 0x5b, g: 0x5d, b: 0x61),
    hi: Rgb(r: 0x8b, g: 0x8d, b: 0x91),
    lo: Rgb(r: 0x23, g: 0x25, b: 0x29),
    divider: Rgb(r: 0x0b, g: 0x0d, b: 0x11),
    text: Rgb(r: 0xa4, g: 0xa6, b: 0xaa),
    shadow: Rgb(r: 0x0e, g: 0x10, b: 0x14),
    dimTop: true
  )

proc rgb*(hex: uint32): Rgb =
  ## Convert a 24-bit 0xRRGGBB integer literal into an Rgb triple.
  Rgb(
    r: uint8((hex shr 16) and 0xFF'u32),
    g: uint8((hex shr 8) and 0xFF'u32),
    b: uint8(hex and 0xFF'u32)
  )

proc setPx*(c: var PixelCanvas, x, y: int, col: Rgb) =
  ## Write one pixel clipped safely to the 72x72 canvas.
  if x >= 0 and x < CanvasSize and y >= 0 and y < CanvasSize:
    c.pixels[y * CanvasSize + x] = col

proc fillRect*(c: var PixelCanvas, x, y, w, h: int, col: Rgb) =
  ## Fill a solid rectangle clipped to the 72x72 canvas.
  for py in y ..< (y + h):
    for px in x ..< (x + w):
      c.setPx(px, py, col)

proc drawSlash*(c: var PixelCanvas, x0, y0, x1, y1: int, col: Rgb, thickness = 2) =
  ## Draw a crisp diagonal slash across an icon for blocked or error states.
  let steps = max(abs(x1 - x0), abs(y1 - y0))
  if steps <= 0: return
  for i in 0 .. steps:
    let
      px = x0 + (x1 - x0) * i div steps
      py = y0 + (y1 - y0) * i div steps
    c.fillRect(px, py, thickness, thickness, col)

proc stoneHash(bx, by: int): int =
  ## Deterministically pick a stone-tile shade index in 0..3 for a 4x4 tile coordinate.
  var h = uint32(bx * 374761393 + by * 668265263)
  h = (h xor (h shr 13)) * 1274126177'u32
  int((h xor (h shr 16)) and 3'u32)

proc newButtonCanvas*(theme: ButtonTheme): PixelCanvas =
  ## Initialize a 72x72 canvas with Knobby's beveled 4px border, stone-tile top panel, divider, and dark bottom band.
  for y in 0 ..< CanvasSize:
    for x in 0 ..< CanvasSize:
      if x == 0 or y == 0 or x == CanvasSize - 1 or y == CanvasSize - 1:
        result.setPx(x, y, OutlineCol)
      elif x == CanvasSize - 2 or y == CanvasSize - 2:
        result.setPx(x, y, theme.lo)
      elif x == 1 or y == 1:
        result.setPx(x, y, theme.hi)
      elif x < 4 or x > CanvasSize - 5 or y < 4 or y > CanvasSize - 5:
        result.setPx(x, y, theme.border)
      elif y == 45 or y == 46:
        result.setPx(x, y, theme.divider)
      elif y < 45:
        let shade = stoneHash(x div 4, y div 4)
        let col = if theme.dimTop: StoneTopDim[shade] else: StoneTopBright[shade]
        result.setPx(x, y, col)
      else:
        let shade = stoneHash(x div 4 + 17, y div 4 + 31)
        result.setPx(x, y, StoneBotDark[shade])

proc drawSprite*(c: var PixelCanvas, art: openArray[string], palette: Table[char, Rgb],
    scale = 2, centerY = 24, centerX = 36) =
  ## Blit an ASCII pixel-art sprite centered in the upper stone panel using integer pixel scaling.
  if art.len == 0: return
  var maxW = 0
  for row in art:
    if row.len > maxW: maxW = row.len
  let
    totalW = maxW * scale
    totalH = art.len * scale
    ox = centerX - totalW div 2
    oy = centerY - totalH div 2
  for ry, row in art:
    for rx, ch in row:
      if ch != '.' and ch != ' ' and palette.hasKey(ch):
        c.fillRect(ox + rx * scale, oy + ry * scale, scale, scale, palette[ch])

proc glyph3x5(ch: char): array[5, string] =
  ## Return a crisp 3x5 uppercase pixel bitmap glyph for compact two-line and single-line labels.
  case ch.toUpperAscii()
  of 'A': [".#.", "#.#", "###", "#.#", "#.#"]
  of 'B': ["##.", "#.#", "##.", "#.#", "##."]
  of 'C': [".##", "#..", "#..", "#..", ".##"]
  of 'D': ["##.", "#.#", "#.#", "#.#", "##."]
  of 'E': ["###", "#..", "##.", "#..", "###"]
  of 'F': ["###", "#..", "##.", "#..", "#.."]
  of 'G': [".##", "#..", "#.#", "#.#", ".##"]
  of 'H': ["#.#", "#.#", "###", "#.#", "#.#"]
  of 'I': ["###", ".#.", ".#.", ".#.", "###"]
  of 'J': ["..#", "..#", "..#", "#.#", ".#."]
  of 'K': ["#.#", "#.#", "##.", "#.#", "#.#"]
  of 'L': ["#..", "#..", "#..", "#..", "###"]
  of 'M': ["#.#", "###", "###", "#.#", "#.#"]
  of 'N': ["###", "#.#", "#.#", "#.#", "#.#"]
  of 'O': [".#.", "#.#", "#.#", "#.#", ".#."]
  of 'P': ["##.", "#.#", "##.", "#..", "#.."]
  of 'Q': [".#.", "#.#", "#.#", "###", "..#"]
  of 'R': ["##.", "#.#", "##.", "#.#", "#.#"]
  of 'S': [".##", "#..", ".#.", "..#", "##."]
  of 'T': ["###", ".#.", ".#.", ".#.", ".#."]
  of 'U': ["#.#", "#.#", "#.#", "#.#", "###"]
  of 'V': ["#.#", "#.#", "#.#", "#.#", ".#."]
  of 'W': ["#.#", "#.#", "###", "###", "#.#"]
  of 'X': ["#.#", "#.#", ".#.", "#.#", "#.#"]
  of 'Y': ["#.#", "#.#", ".#.", ".#.", ".#."]
  of 'Z': ["###", "..#", ".#.", "#..", "###"]
  of '0': ["###", "#.#", "#.#", "#.#", "###"]
  of '1': [".#.", "##.", ".#.", ".#.", "###"]
  of '2': ["###", "..#", "###", "#..", "###"]
  of '3': ["###", "..#", "###", "..#", "###"]
  of '4': ["#.#", "#.#", "###", "..#", "..#"]
  of '5': ["###", "#..", "###", "..#", "###"]
  of '6': ["###", "#..", "###", "#.#", "###"]
  of '7': ["###", "..#", "..#", ".#.", ".#."]
  of '8': ["###", "#.#", "###", "#.#", "###"]
  of '9': ["###", "#.#", "###", "..#", "###"]
  of '+': ["...", ".#.", "###", ".#.", "..."]
  of '-': ["...", "...", "###", "...", "..."]
  of ':': ["...", ".#.", "...", ".#.", "..."]
  else: ["...", "...", "...", "...", "..."]

proc glyph5x5(ch: char): seq[string] =
  ## Return a crisp proportional 3-to-5 pixel wide by 5 pixel tall bitmap glyph for ultra-clear M/W/N letters.
  case ch.toUpperAscii()
  of 'M': @["#...#", "##.##", "#.#.#", "#...#", "#...#"]
  of 'W': @["#...#", "#...#", "#.#.#", "##.##", "#...#"]
  of 'N': @["#..#", "##.#", "#.##", "#..#", "#..#"]
  of 'I': @["###", ".#.", ".#.", ".#.", "###"]
  of ' ': @["..", "..", "..", "..", ".."]
  else:
    let g = glyph3x5(ch)
    @[g[0], g[1], g[2], g[3], g[4]]

proc measureText(text: string, sx: int, spacing: int, proportional: bool): int =
  ## Compute pixel width of a bitmap string in the lower label band.
  for i, ch in text:
    let w = if proportional: glyph5x5(ch)[0].len * sx else: 3 * sx
    result += w
    if i + 1 < text.len:
      result += spacing

proc drawPixelText(c: var PixelCanvas, text: string, yTop: int, theme: ButtonTheme,
    sx: int, rowHeights: array[5, int], spacing: int, proportional = true) =
  ## Draw centered bitmap pixel text with Knobby's crisp 1px colored drop shadow clipped inside the label band.
  let totalW = measureText(text, sx, spacing, proportional)
  var xCur = (CanvasSize - totalW) div 2
  for ch in text:
    let rows = if proportional: glyph5x5(ch) else: @(glyph3x5(ch))
    let gw = rows[0].len
    var yRow = yTop
    for ry, row in rows:
      let rh = rowHeights[ry]
      for rx, cell in row:
        if cell == '#':
          for dy in 0 ..< rh:
            let py = yRow + 1 + dy
            if py <= 67:
              for dx in 0 ..< sx:
                let px = xCur + rx * sx + 1 + dx
                if px >= 4 and px <= 67:
                  c.setPx(px, py, theme.shadow)
      yRow += rh
    yRow = yTop
    for ry, row in rows:
      let rh = rowHeights[ry]
      for rx, cell in row:
        if cell == '#':
          for dy in 0 ..< rh:
            let py = yRow + dy
            if py <= 67:
              for dx in 0 ..< sx:
                let px = xCur + rx * sx + dx
                if px >= 4 and px <= 67:
                  c.setPx(px, py, theme.text)
      yRow += rh
    xCur += gw * sx + spacing

proc drawLabel*(c: var PixelCanvas, theme: ButtonTheme, line1: string, line2 = "") =
  ## Render one large centered label or two crisp stacked pixel labels inside the dark bottom band (y=47..67).
  const
    TallRows = [2, 2, 2, 2, 2]
    TwoLineRows = [2, 1, 2, 1, 2] # 8px tall per line so two rows have a crisp dark gap inside y=47..67.
  if line2.len == 0:
    let
      propFit2 = measureText(line1, 2, 2, true) <= 60
      compactFit2 = measureText(line1, 2, 1, false) <= 62
    if propFit2:
      c.drawPixelText(line1, 52, theme, sx = 2, rowHeights = TallRows, spacing = 2, proportional = true)
    elif compactFit2:
      c.drawPixelText(line1, 52, theme, sx = 2, rowHeights = TallRows, spacing = 1, proportional = false)
    else:
      c.drawPixelText(line1, 52, theme, sx = 1, rowHeights = TallRows, spacing = 2, proportional = true)
  else:
    for idx, line in [line1, line2]:
      let y = if idx == 0: 48 else: 58
      let
        fit2p = measureText(line, 2, 1, true) <= 62
        fit2c = measureText(line, 2, 1, false) <= 62
      if fit2p:
        c.drawPixelText(line, y, theme, sx = 2, rowHeights = TwoLineRows, spacing = 1, proportional = true)
      elif fit2c:
        c.drawPixelText(line, y, theme, sx = 2, rowHeights = TwoLineRows, spacing = 1, proportional = false)
      else:
        c.drawPixelText(line, y + 1, theme, sx = 1, rowHeights = [1, 1, 1, 1, 1], spacing = 1, proportional = true)

proc saveButtonPng*(c: PixelCanvas, outPath: string) =
  ## Encode the 72x72 RGBA pixel buffer to a lossless PNG file using ffmpeg.
  createDir(outPath.parentDir())
  var raw = newString(CanvasSize * CanvasSize * 4)
  for i, px in c.pixels:
    let o = i * 4
    raw[o + 0] = char(px.r)
    raw[o + 1] = char(px.g)
    raw[o + 2] = char(px.b)
    raw[o + 3] = '\255'
  let args = @[
    "-y", "-v", "error",
    "-f", "rawvideo", "-pix_fmt", "rgba",
    "-s", "72x72", "-i", "pipe:0",
    outPath
  ]
  let p = startProcess("ffmpeg", args = args, options = {poUsePath})
  p.inputStream.write(raw)
  p.inputStream.flush()
  p.inputStream.close()
  let code = waitForExit(p)
  close(p)
  if code != 0:
    quit("ffmpeg failed writing " & outPath, 1)
