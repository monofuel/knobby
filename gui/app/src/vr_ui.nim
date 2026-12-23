import
  std/[json, math, os, strutils, tables],
  chroma, pixie, vmath,
  knobby/[actions, bindings, button_config, controls_state, obs_state, status],
  ./[button_editor_model, observers, vr_panel_math]

type
  VrHitKind* = enum
    vhNone
    vhSideCycle
    vhPinToggle
    vhDeckKey
    vhMixerButton
    vhFader

  VrHitTarget* = object
    kind*: VrHitKind
    index*: int

  VrUiEventKind* = enum
    veNone
    veDeckKey
    veMixerButton
    veFader
    veSideCycle
    vePinToggle

  VrUiEvent* = object
    kind*: VrUiEventKind
    index*: int
    value*: int

  KeyFrames = object
    frames: seq[tuple[path: string, durationMs: int]]

  VrUi* = ref object
    canvas*: Image
    typeface: Typeface
    side*: WristSide
    pinned*: bool
    hover*: VrHitTarget
    cursorValid*: bool
    cursorX*, cursorY*: float32
    triggerHeld*: bool
    draggingFader*: int
    localFaderValues*: array[4, int]
    localFaderUntilMs*: array[4, int64]
    localDeckFlashMs*: array[DeckKeyCount, int64]
    localMixerFlashMs*: array[MixerKeyCount, int64]
    manifestPath: string
    manifest: JsonNode
    tileCache: Table[string, Image]
    tileCacheBytes: int
    lastRenderSignature: string
    hasAnimatedKey*: bool

const
  CanvasWidth* = 1440
  CanvasHeight* = 540
  LaserTexWidth* = 16
  LaserTexHeight* = 256
  CursorTexSize* = 32
  OuterPad = 14'f32
  HeaderHeight = 50'f32
  HeaderGap = 10'f32
  BodyTop = OuterPad + HeaderHeight + HeaderGap
  BodyHeight = CanvasHeight.float32 - BodyTop - OuterPad
  SectionGap = 12'f32

  # Left section: 12 regular Arduino MIDI buttons (4x3 grid with labels).
  MixerBoxX = OuterPad
  MixerBoxW = 488'f32
  MixerPad = 12'f32
  MixerCols = 4
  MixerRows = 3
  MixerGap = 10'f32
  MixerTileW = floor((MixerBoxW - MixerPad * 2 - (MixerCols - 1).float32 * MixerGap) / MixerCols.float32)
  MixerTileH = floor((BodyHeight - MixerPad * 2 - (MixerRows - 1).float32 * MixerGap) / MixerRows.float32)
  MixerGridW = MixerCols.float32 * MixerTileW + (MixerCols - 1).float32 * MixerGap
  MixerGridH = MixerRows.float32 * MixerTileH + (MixerRows - 1).float32 * MixerGap
  MixerOriginX = MixerBoxX + floor((MixerBoxW - MixerGridW) * 0.5'f32)
  MixerOriginY = BodyTop + floor((BodyHeight - MixerGridH) * 0.5'f32)

  # Middle section: 4 PipeWire volume sliders.
  FaderBoxX = MixerBoxX + MixerBoxW + SectionGap
  FaderBoxW = 270'f32
  FaderPad = 10'f32
  FaderCount = 4
  FaderGap = 8'f32
  FaderColW = floor((FaderBoxW - FaderPad * 2 - (FaderCount - 1).float32 * FaderGap) / FaderCount.float32)
  FaderGridW = FaderCount.float32 * FaderColW + (FaderCount - 1).float32 * FaderGap
  FaderOriginX = FaderBoxX + floor((FaderBoxW - FaderGridW) * 0.5'f32)
  FaderTrackTop = BodyTop + 44'f32
  FaderTrackBottom = BodyTop + BodyHeight - 44'f32
  FaderTrackH = FaderTrackBottom - FaderTrackTop

  # Right section: 15 Stream Deck graphical buttons (5x3 grid).
  DeckBoxX = FaderBoxX + FaderBoxW + SectionGap
  DeckBoxW = CanvasWidth.float32 - DeckBoxX - OuterPad
  DeckCols = 5
  DeckRows = 3
  DeckGap = 12'f32
  DeckTileSize = 112'f32
  DeckGridW = DeckCols.float32 * DeckTileSize + (DeckCols - 1).float32 * DeckGap
  DeckGridH = DeckRows.float32 * DeckTileSize + (DeckRows - 1).float32 * DeckGap
  DeckOriginX = DeckBoxX + floor((DeckBoxW - DeckGridW) * 0.5'f32)
  DeckOriginY = BodyTop + floor((BodyHeight - DeckGridH) * 0.5'f32)

  # Header action pills (right side).
  PillHeight = 34'f32
  PillY = OuterPad + floor((HeaderHeight - PillHeight) * 0.5'f32)
  PillGap = 8'f32
  PinPillW = 96'f32
  SidePillW = 128'f32
  PinPillX = CanvasWidth.float32 - OuterPad - 8'f32 - PinPillW
  SidePillX = PinPillX - PillGap - SidePillW

  LocalFlashMs = 260'i64
  LocalFaderHoldMs = 450'i64
  TileCacheLimitBytes = 24 * 1024 * 1024
  BuiltinPrefix = "builtin:"
  FontBytes = staticRead(currentSourcePath().parentDir().parentDir() / "assets" / "DejaVuSans.ttf")
  DeckAssetDirectory = currentSourcePath().parentDir().parentDir().parentDir().parentDir() /
    "assets" / "stream_deck"
  BuiltinNormal = static:
    var images: array[DeckKeyCount, string]
    for index in 0..<DeckKeyCount:
      images[index] = staticRead(DeckAssetDirectory / ($(index + 1) & "-normal.jpg"))
    images
  BuiltinPressed = static:
    var images: array[DeckKeyCount, string]
    for index in 0..<DeckKeyCount:
      images[index] = staticRead(DeckAssetDirectory / ($(index + 1) & "-pressed.jpg"))
    images
  ColorPanelBg = rgba(16, 19, 25, 242)
  ColorPanelBorder = rgba(96, 178, 168, 220)
  ColorSectionBg = rgba(25, 29, 37, 235)
  ColorSectionBorder = rgba(52, 60, 74, 210)
  ColorTileBg = rgba(36, 42, 52, 255)
  ColorTileDim = rgba(29, 34, 42, 255)
  ColorTileHover = rgba(54, 64, 79, 255)
  ColorTileActive = rgba(166, 224, 210, 255)
  ColorAccent = rgba(107, 187, 176, 255)
  ColorAccentStrong = rgba(132, 226, 214, 255)
  ColorText = rgba(236, 240, 246, 255)
  ColorTextDark = rgba(18, 22, 28, 255)
  ColorMuted = rgba(154, 165, 182, 255)
  ColorDimText = rgba(105, 115, 130, 255)
  ColorTrackBg = rgba(15, 18, 24, 255)
  ColorConnected = rgba(96, 216, 152, 255)
  ColorDisconnected = rgba(235, 118, 108, 255)
  ColorPillBg = rgba(38, 44, 56, 255)
  ColorPillHover = rgba(58, 69, 86, 255)
  ColorPillPinned = rgba(107, 187, 176, 255)
  ColorCursorOuter = rgba(18, 24, 30, 220)
  ColorCursorInner = rgba(154, 244, 232, 255)
  ColorCursorActive = rgba(255, 218, 114, 255)

proc newVrUi*(side = wsLeftOuter): VrUi =
  ## Initialize the offscreen Pixie canvas and font resources for the 3-section VR overlay.
  result = VrUi(
    canvas: newImage(CanvasWidth, CanvasHeight),
    typeface: parseTtf(FontBytes),
    side: side,
    draggingFader: -1,
    localFaderValues: [-1, -1, -1, -1]
  )

proc buildCursorTexture*(): Image =
  ## Build a static premultiplied 32x32 glowing reticle texture positioned at 90Hz via overlay transform.
  result = newImage(CursorTexSize, CursorTexSize)
  let
    center = (CursorTexSize.float32 - 1.0'f32) * 0.5'f32
    outerR = 13.5'f32
    innerR = 8.5'f32
  for y in 0..<CursorTexSize:
    for x in 0..<CursorTexSize:
      let
        dx = x.float32 - center
        dy = y.float32 - center
        dist = sqrt(dx * dx + dy * dy)
      if dist <= outerR:
        let
          edgeAlpha = clamp((outerR - dist) / 1.8'f32, 0.0'f32, 1.0'f32)
          innerMix = clamp((innerR - dist) / 1.5'f32, 0.0'f32, 1.0'f32)
          r = 22.0'f32 * (1.0'f32 - innerMix) + 160.0'f32 * innerMix
          g = 28.0'f32 * (1.0'f32 - innerMix) + 248.0'f32 * innerMix
          b = 36.0'f32 * (1.0'f32 - innerMix) + 238.0'f32 * innerMix
          a = edgeAlpha * (0.86'f32 + 0.14'f32 * innerMix)
        result[x, y] = rgbx(
          uint8(round(r * a)),
          uint8(round(g * a)),
          uint8(round(b * a)),
          uint8(round(a * 255.0'f32))
        )

proc buildLaserTexture*(active: bool): Image =
  ## Build a premultiplied vertical laser beam texture (top = tip, bottom = controller) for 3D aiming.
  result = newImage(LaserTexWidth, LaserTexHeight)
  let
    coreR = if active: 255'f32 else: 145'f32
    coreG = if active: 222'f32 else: 245'f32
    coreB = if active: 118'f32 else: 235'f32
    centerX = (LaserTexWidth.float32 - 1.0'f32) * 0.5'f32
  for y in 0..<LaserTexHeight:
    let
      vNorm = y.float32 / float32(LaserTexHeight - 1)
      baseFade = clamp((1.0'f32 - vNorm) / 0.14'f32, 0.0'f32, 1.0'f32)
      tipBoost = if y < 12: 1.0'f32 else: 0.0'f32
    for x in 0..<LaserTexWidth:
      let
        dx = abs(x.float32 - centerX)
        halfW = if y < 12: 4.5'f32 else: 3.0'f32
        radial = clamp(1.0'f32 - dx / halfW, 0.0'f32, 1.0'f32)
        alpha = clamp((radial * 0.96'f32 + tipBoost * radial * 0.35'f32) * baseFade, 0.0'f32, 1.0'f32)
        a8 = uint8(round(alpha * 255.0'f32))
      result[x, y] = rgbx(
        uint8(round(coreR * alpha)),
        uint8(round(coreG * alpha)),
        uint8(round(coreB * alpha)),
        a8
      )

proc mixerTileRect*(row, col: int): Rect =
  ## Return pixel bounds for a regular MIDI mixer button cell on the left side.
  rect(
    MixerOriginX + col.float32 * (MixerTileW + MixerGap),
    MixerOriginY + row.float32 * (MixerTileH + MixerGap),
    MixerTileW,
    MixerTileH
  )

proc faderColumnRect*(index: int): Rect =
  ## Return pixel bounds for PipeWire fader column 0..3 in the middle section.
  rect(
    FaderOriginX + index.float32 * (FaderColW + FaderGap),
    BodyTop + 8'f32,
    FaderColW,
    BodyHeight - 16'f32
  )

proc deckTileRect*(index: int): Rect =
  ## Return pixel bounds for zero-based Stream Deck graphical key 0..14 on the right side.
  let
    col = index mod DeckCols
    row = index div DeckCols
  rect(
    DeckOriginX + col.float32 * (DeckTileSize + DeckGap),
    DeckOriginY + row.float32 * (DeckTileSize + DeckGap),
    DeckTileSize,
    DeckTileSize
  )

proc sidePillRect*(): Rect =
  ## Return pixel bounds for the wrist orientation cycle pill.
  rect(SidePillX, PillY, SidePillW, PillHeight)

proc pinPillRect*(): Rect =
  ## Return pixel bounds for the Wrist/Pin toggle pill.
  rect(PinPillX, PillY, PinPillW, PillHeight)

proc containsPoint(bounds: Rect, x, y: float32): bool =
  ## Check whether pixel coordinates fall inside a UI rectangle.
  x >= bounds.x and x <= bounds.x + bounds.w and y >= bounds.y and y <= bounds.y + bounds.h

proc hitTest*(ui: VrUi, x, y: float32): VrHitTarget =
  ## Map canvas pixel coordinates to the interactive VR control across all three sections.
  if sidePillRect().containsPoint(x, y):
    return VrHitTarget(kind: vhSideCycle)
  if pinPillRect().containsPoint(x, y):
    return VrHitTarget(kind: vhPinToggle)
  for row in 0..<MixerRows:
    for col in 0..<MixerCols:
      if mixerTileRect(row, col).containsPoint(x, y):
        return VrHitTarget(kind: vhMixerButton, index: ButtonGrid[row][col])
  for index in 0..<FaderCount:
    if faderColumnRect(index).containsPoint(x, y):
      return VrHitTarget(kind: vhFader, index: index)
  for index in 0..<DeckKeyCount:
    if deckTileRect(index).containsPoint(x, y):
      return VrHitTarget(kind: vhDeckKey, index: index + 1)
  VrHitTarget(kind: vhNone)

proc yToFaderMidi*(y: float32): int =
  ## Convert a canvas Y coordinate along the fader track into a MIDI value in 0..127.
  let norm = clamp((FaderTrackBottom - y) / FaderTrackH, 0.0'f32, 1.0'f32)
  let raw = int(round(norm * 127.0'f32))
  if raw <= 2: 0
  elif raw >= 125: 127
  else: raw

proc updatePointer*(
  ui: VrUi,
  hit: RayHit,
  triggerDown: bool,
  timeMs: int64
): VrUiEvent =
  ## Update hover state, trigger edge actions, and active fader dragging from a ray hit.
  let
    wasDown = ui.triggerHeld
    justPressed = triggerDown and not wasDown
    justReleased = not triggerDown and wasDown
  ui.triggerHeld = triggerDown
  if hit.hit:
    ui.cursorValid = hit.inBounds or ui.draggingFader >= 0
    ui.cursorX = clamp(hit.u, 0.0'f32, 1.0'f32) * CanvasWidth.float32
    ui.cursorY = clamp(hit.v, 0.0'f32, 1.0'f32) * CanvasHeight.float32
  else:
    ui.cursorValid = false

  if ui.draggingFader >= 0:
    let index = ui.draggingFader
    if hit.hit:
      let value = yToFaderMidi(ui.cursorY)
      if ui.localFaderValues[index] != value or justReleased:
        ui.localFaderValues[index] = value
        ui.localFaderUntilMs[index] = timeMs + LocalFaderHoldMs
        result = VrUiEvent(kind: veFader, index: index, value: value)
    if not triggerDown:
      ui.draggingFader = -1
    ui.hover = VrHitTarget(kind: vhFader, index: index)
    return

  ui.hover =
    if hit.inBounds: ui.hitTest(ui.cursorX, ui.cursorY)
    else: VrHitTarget(kind: vhNone)

  if justPressed and ui.hover.kind != vhNone:
    case ui.hover.kind
    of vhSideCycle:
      ui.side = ui.side.nextWristSide()
      result = VrUiEvent(kind: veSideCycle)
    of vhPinToggle:
      ui.pinned = not ui.pinned
      result = VrUiEvent(kind: vePinToggle)
    of vhDeckKey:
      let key = ui.hover.index
      if key in 1..DeckKeyCount:
        ui.localDeckFlashMs[key - 1] = timeMs
        result = VrUiEvent(kind: veDeckKey, index: key)
    of vhMixerButton:
      let note = ui.hover.index
      if note in 1..MixerKeyCount:
        ui.localMixerFlashMs[note - 1] = timeMs
        result = VrUiEvent(kind: veMixerButton, index: note)
    of vhFader:
      let
        index = ui.hover.index
        value = yToFaderMidi(ui.cursorY)
      ui.draggingFader = index
      ui.localFaderValues[index] = value
      ui.localFaderUntilMs[index] = timeMs + LocalFaderHoldMs
      result = VrUiEvent(kind: veFader, index: index, value: value)
    of vhNone:
      discard

proc makeFont(ui: VrUi, size: float32, textColor: ColorRGBA): Font =
  ## Create a configured Pixie font using the bundled DejaVuSans typeface.
  result = newFont(ui.typeface)
  result.size = size
  result.paint = color(textColor)

proc ensureManifest(ui: VrUi, state: ViewerState) =
  ## Load the immutable prepared artwork manifest whenever the daemon publishes a new path.
  if state.buttons.isNil:
    return
  let path = state.buttons{"manifestPath"}.getStr()
  if path.len == 0 or path == ui.manifestPath:
    return
  try:
    ui.manifest = parseFile(path)
    ui.manifestPath = path
  except CatchableError:
    ui.manifest = nil
    ui.manifestPath = ""

proc resolveKeyFrames(ui: VrUi, state: ViewerState, key: int, pressed: bool): KeyFrames =
  ## Resolve the live prepared artwork frames for one Stream Deck key, honoring drawers and states.
  if ui.manifest.isNil or state.buttons.isNil:
    return
  let
    menu = state.buttons{"deckMenu"}.getStr()
    drawer = state.buttons{"deckDrawer"}.getStr()
    menuKey = state.buttons{"deckMenuKey"}.getInt(LegacyMenuKey)
  if menu.len == 0:
    return
  let
    effectiveMenu = effectiveDeckMenu(menu, drawer, key, menuKey)
    rawEntry = ui.manifest{"menus"}{effectiveMenu}{$key}
  if rawEntry.isNil or rawEntry.kind != JObject:
    return
  let
    obsNode = if state.obs.isNil: unavailableObsStatus() else: state.obs
    ctrlNode = if state.controls.isNil: unavailableControlStatus() else: state.controls
    indicators = %*{"obs": obsNode, "controls": ctrlNode}
    entry = selectKeyVisual(rawEntry, indicators)
  if entry.isNil or entry.kind != JObject:
    return
  if entry.hasKey("builtinNumber"):
    let number = entry["builtinNumber"].getInt()
    if number in 1..DeckKeyCount:
      result.frames.add((BuiltinPrefix & $number & (if pressed: ":pressed" else: ":normal"), 0))
  elif pressed and entry{"pressed"}.getStr().len > 0:
    result.frames.add((entry["pressed"].getStr(), 0))
  else:
    for frame in entry{"normal"}.getElems():
      let path = frame{"path"}.getStr()
      if path.len > 0:
        result.frames.add((path, max(frame{"durationMs"}.getInt(100), 1)))

proc activeFramePath(frames: KeyFrames, timeMs: int64): string =
  ## Pick the frame due at `timeMs` for static or animated key artwork.
  if frames.frames.len == 0:
    return ""
  if frames.frames.len == 1:
    return frames.frames[0].path
  var total = 0
  for frame in frames.frames:
    total += max(frame.durationMs, 1)
  var offset = int(max(timeMs, 0'i64) mod total.int64)
  for frame in frames.frames:
    result = frame.path
    offset -= max(frame.durationMs, 1)
    if offset < 0:
      break

proc loadTileImage(ui: VrUi, path: string): Image =
  ## Decode and cache an upright Stream Deck key image for fast compositing.
  if path.len == 0:
    return nil
  if path in ui.tileCache:
    return ui.tileCache[path]
  try:
    let bytes =
      if path.startsWith(BuiltinPrefix):
        let parts = path[BuiltinPrefix.len..^1].split(':')
        let index = parseInt(parts[0]) - 1
        if index notin 0..<DeckKeyCount:
          return nil
        if parts.len > 1 and parts[1] == "pressed": BuiltinPressed[index]
        else: BuiltinNormal[index]
      else:
        readPreparedFrame(path)
    let img = decodeImage(bytes)
    img.flipHorizontal()
    img.flipVertical()
    if ui.tileCacheBytes > TileCacheLimitBytes:
      ui.tileCache.clear()
      ui.tileCacheBytes = 0
    ui.tileCache[path] = img
    ui.tileCacheBytes += img.width * img.height * 4
    img
  except CatchableError:
    nil

proc shortFaderLabel(raw: string, index: int): string =
  ## Keep fader column titles short, capitalized, and single-line in VR.
  let cleaned = raw.strip()
  if cleaned.len == 0:
    const Fallbacks = ["Master", "Browser", "Spotify", "Games"]
    return Fallbacks[index]
  let firstWord = cleaned.splitWhitespace()[0]
  if firstWord.toLowerAscii() == "browsers":
    return "Browser"
  let capped = capitalizeAscii(firstWord)
  if capped.len <= 7: capped else: capped[0..6]

proc observedAudioPercent(state: ViewerState, index: int): int =
  ## Fall back to observed PipeWire channel percentage when a physical fader is unobserved.
  let channels =
    if index == 0:
      state.audio.master.channels
    elif index - 1 in 0..2 and state.faderStreams[index - 1].len > 0:
      state.faderStreams[index - 1][0].channels
    else:
      @[]
  for entry in channels:
    let pctPos = entry.find('%')
    if pctPos > 0:
      var start = pctPos - 1
      while start > 0 and entry[start - 1] in Digits:
        dec start
      try:
        return clamp(parseInt(entry[start..<pctPos]), 0, 100)
      except ValueError:
        discard
  -1

proc displayFaderPercent(ui: VrUi, state: ViewerState, index: int, timeMs: int64): tuple[known: bool, percent: int] =
  ## Choose the freshest fader level from active VR drags, physical MIDI, or observed PipeWire audio.
  if ui.draggingFader == index or (ui.localFaderValues[index] >= 0 and timeMs <= ui.localFaderUntilMs[index]):
    return (true, faderPercent(ui.localFaderValues[index]))
  let midiVal = state.faderPosition(index)
  if midiVal >= 0:
    return (true, faderPercent(midiVal))
  let audioPct = observedAudioPercent(state, index)
  if audioPct >= 0:
    return (true, audioPct)
  (false, 0)

proc drawPill(ui: VrUi, ctx: Context, bounds: Rect, label: string, hovered, active: bool) =
  ## Draw one rounded header pill button with crisp VR contrast.
  ctx.fillStyle =
    if active: ColorPillPinned
    elif hovered: ColorPillHover
    else: ColorPillBg
  ctx.fillRoundedRect(bounds, 9'f32)
  ctx.strokeStyle = if hovered or active: ColorAccentStrong else: ColorSectionBorder
  ctx.lineWidth = if hovered: 2.0'f32 else: 1.5'f32
  ctx.strokeRoundedRect(bounds, 9'f32)
  let
    textColor = if active: ColorTextDark else: ColorText
    font = ui.makeFont(14.5'f32, textColor)
  ui.canvas.fillText(font, label, transform = translate(vec2(bounds.x, bounds.y)),
    bounds = vec2(bounds.w, bounds.h), hAlign = CenterAlign, vAlign = MiddleAlign)

proc renderFrame*(ui: VrUi, state: ViewerState, timeMs: int64, force = false,
    drawInlineCursor = false): bool =
  ## Render the full 3-section VR panel (Mixer buttons | Sliders | Stream Deck) when visible state changes.
  ui.ensureManifest(state)

  var
    deckPaths: array[DeckKeyCount, string]
    deckLit: array[DeckKeyCount, bool]
    mixerLit: array[MixerKeyCount, bool]
    faderDisplay: array[FaderCount, tuple[known: bool, percent: int]]
    animated = false
  let
    connected = state.mixerError.len == 0
    wallMs = nowMs()
    deckMenu = if not state.buttons.isNil: state.buttons{"deckMenu"}.getStr("root") else: "offline"
    deckDrawer = if not state.buttons.isNil: state.buttons{"deckDrawer"}.getStr() else: ""
    mixerMenu = if not state.buttons.isNil: state.buttons{"mixerMenu"}.getStr("root") else: "offline"

  for index in 0..<DeckKeyCount:
    let
      localLit = ui.localDeckFlashMs[index] > 0 and timeMs - ui.localDeckFlashMs[index] < LocalFlashMs
      physLit = state.deckConnected and buttonLit(state.deckHeld[index], state.deckPressedMs[index], wallMs)
    deckLit[index] = localLit or physLit
    let frames = ui.resolveKeyFrames(state, index + 1, deckLit[index])
    if frames.frames.len > 1:
      animated = true
    deckPaths[index] = activeFramePath(frames, timeMs)
  ui.hasAnimatedKey = animated

  for note in 1..MixerKeyCount:
    let
      localLit = ui.localMixerFlashMs[note - 1] > 0 and timeMs - ui.localMixerFlashMs[note - 1] < LocalFlashMs
      physLit = connected and state.snapshot.mixer.port.len > 0 and
        buttonLit(state.snapshot.mixer.held[note - 1], state.snapshot.mixer.lastPressMs[note - 1], wallMs)
    mixerLit[note - 1] = localLit or physLit

  for index in 0..<FaderCount:
    faderDisplay[index] = ui.displayFaderPercent(state, index, timeMs)

  let
    catalog = if connected and not state.snapshot.catalog.isNil: state.snapshot.catalog else: bindingCatalog()
    cx = if drawInlineCursor and ui.cursorValid: int(round(ui.cursorX)) else: -1
    cy = if drawInlineCursor and ui.cursorValid: int(round(ui.cursorY)) else: -1
  var sig = $ord(ui.side) & "|" & $ui.pinned & "|" & $connected & "|" &
    deckMenu & "|" & deckDrawer & "|" & mixerMenu & "|" & $ord(ui.hover.kind) & ":" &
    $ui.hover.index & "|" & $cx & "," & $cy & "|" & $ui.draggingFader
  for index in 0..<FaderCount:
    sig.add("|f" & $faderDisplay[index].known & ":" & $faderDisplay[index].percent)
  for index in 0..<DeckKeyCount:
    sig.add("|d" & $deckLit[index] & ":" & deckPaths[index])
  for note in 1..MixerKeyCount:
    let label = catalog{"buttons"}{note - 1}{"label"}.getStr()
    sig.add("|m" & $mixerLit[note - 1] & ":" & label)

  if not force and sig == ui.lastRenderSignature:
    return false
  ui.lastRenderSignature = sig

  ui.canvas.fill(rgba(0, 0, 0, 0))
  let ctx = newContext(ui.canvas)

  # Outer panel frame.
  let panelRect = rect(4'f32, 4'f32, CanvasWidth.float32 - 8'f32, CanvasHeight.float32 - 8'f32)
  ctx.fillStyle = ColorPanelBg
  ctx.fillRoundedRect(panelRect, 18'f32)
  ctx.strokeStyle = ColorPanelBorder
  ctx.lineWidth = 2.5'f32
  ctx.strokeRoundedRect(panelRect, 18'f32)

  # Header strip.
  let headerRect = rect(OuterPad, OuterPad, CanvasWidth.float32 - OuterPad * 2, HeaderHeight)
  ctx.fillStyle = ColorSectionBg
  ctx.fillRoundedRect(headerRect, 12'f32)
  ctx.strokeStyle = ColorSectionBorder
  ctx.lineWidth = 1.5'f32
  ctx.strokeRoundedRect(headerRect, 12'f32)

  ctx.fillStyle = if connected: ColorConnected else: ColorDisconnected
  ctx.fillCircle(circle(vec2(OuterPad + 22'f32, OuterPad + HeaderHeight * 0.5'f32), 6.5'f32))

  let
    titleFont = ui.makeFont(20'f32, ColorText)
    subFont = ui.makeFont(14.5'f32, ColorMuted)
    deckLabel = if deckDrawer.len > 0: deckMenu & " · " & deckDrawer else: deckMenu
    breadcrumb = "Mixer · " & mixerMenu & "    |    Deck · " & deckLabel
  ui.canvas.fillText(titleFont, "KNOBBY",
    transform = translate(vec2(OuterPad + 38'f32, OuterPad)),
    bounds = vec2(118'f32, HeaderHeight), hAlign = LeftAlign, vAlign = MiddleAlign)
  ui.canvas.fillText(subFont, breadcrumb,
    transform = translate(vec2(OuterPad + 162'f32, OuterPad)),
    bounds = vec2(SidePillX - (OuterPad + 174'f32), HeaderHeight), hAlign = LeftAlign, vAlign = MiddleAlign)

  ui.drawPill(ctx, sidePillRect(), wristSideLabel(ui.side),
    ui.hover.kind == vhSideCycle, false)
  ui.drawPill(ctx, pinPillRect(), if ui.pinned: "PINNED" else: "WRIST",
    ui.hover.kind == vhPinToggle, ui.pinned)

  # Left section: 12 regular Arduino MIDI buttons with labels.
  let mixerBox = rect(MixerBoxX, BodyTop, MixerBoxW, BodyHeight)
  ctx.fillStyle = ColorSectionBg
  ctx.fillRoundedRect(mixerBox, 12'f32)
  ctx.strokeStyle = ColorSectionBorder
  ctx.lineWidth = 1.5'f32
  ctx.strokeRoundedRect(mixerBox, 12'f32)

  for row in 0..<MixerRows:
    for col in 0..<MixerCols:
      let
        note = ButtonGrid[row][col]
        bounds = mixerTileRect(row, col)
        hovered = ui.hover.kind == vhMixerButton and ui.hover.index == note
        lit = mixerLit[note - 1]
        label = catalog{"buttons"}{note - 1}{"label"}.getStr(UnassignedTitle)
        unassigned = label.len == 0 or label == UnassignedTitle
      ctx.fillStyle =
        if lit: ColorTileActive
        elif hovered: ColorTileHover
        elif unassigned: ColorTileDim
        else: ColorTileBg
      ctx.fillRoundedRect(bounds, 10'f32)
      ctx.strokeStyle =
        if lit: ColorCursorActive
        elif hovered: ColorAccentStrong
        elif unassigned: rgba(44, 50, 62, 190)
        else: ColorAccent
      ctx.lineWidth = if hovered or lit: 2.8'f32 else: 1.5'f32
      ctx.strokeRoundedRect(bounds, 10'f32)
      let
        noteColor = if lit: ColorTextDark elif unassigned: ColorDimText else: ColorMuted
        labelColor = if lit: ColorTextDark elif unassigned: ColorDimText else: ColorText
        labelSize = if label.len > 10: 13.5'f32 else: 15.5'f32
        noteFont = ui.makeFont(11.5'f32, noteColor)
        labelFont = ui.makeFont(labelSize, labelColor)
      ui.canvas.fillText(noteFont, "NOTE " & $note,
        transform = translate(vec2(bounds.x + 8'f32, bounds.y + 8'f32)),
        bounds = vec2(bounds.w - 16'f32, 18'f32), hAlign = LeftAlign, vAlign = TopAlign)
      ui.canvas.fillText(labelFont, label,
        transform = translate(vec2(bounds.x + 8'f32, bounds.y + 28'f32)),
        bounds = vec2(bounds.w - 16'f32, bounds.h - 36'f32), hAlign = CenterAlign, vAlign = MiddleAlign)

  # Middle section: 4 PipeWire volume faders.
  let faderBox = rect(FaderBoxX, BodyTop, FaderBoxW, BodyHeight)
  ctx.fillStyle = ColorSectionBg
  ctx.fillRoundedRect(faderBox, 12'f32)
  ctx.strokeStyle = ColorSectionBorder
  ctx.lineWidth = 1.5'f32
  ctx.strokeRoundedRect(faderBox, 12'f32)

  for index in 0..<FaderCount:
    let
      colRect = faderColumnRect(index)
      hovered = ui.hover.kind == vhFader and ui.hover.index == index
      dragging = ui.draggingFader == index
      rawLabel = catalog{"faders"}{index}{"label"}.getStr()
      shortLabel = shortFaderLabel(rawLabel, index)
      level = faderDisplay[index]
      trackW = 14'f32
      trackX = colRect.x + floor((colRect.w - trackW) * 0.5'f32)
      trackRect = rect(trackX, FaderTrackTop, trackW, FaderTrackH)

    ctx.fillStyle =
      if dragging: ColorTileHover
      elif hovered: rgba(44, 52, 65, 255)
      else: ColorTileBg
    ctx.fillRoundedRect(colRect, 10'f32)
    ctx.strokeStyle =
      if dragging: ColorCursorActive
      elif hovered: ColorAccentStrong
      else: ColorSectionBorder
    ctx.lineWidth = if dragging or hovered: 2.2'f32 else: 1.2'f32
    ctx.strokeRoundedRect(colRect, 10'f32)

    let nameFont = ui.makeFont(11.5'f32, ColorText)
    ui.canvas.fillText(nameFont, shortLabel,
      transform = translate(vec2(colRect.x + 2'f32, colRect.y + 4'f32)),
      bounds = vec2(colRect.w - 4'f32, 26'f32), hAlign = CenterAlign, vAlign = MiddleAlign)

    ctx.fillStyle = ColorTrackBg
    ctx.fillRoundedRect(trackRect, 7'f32)

    if level.known:
      let
        frac = clamp(level.percent.float32 / 100.0'f32, 0.0'f32, 1.0'f32)
        fillH = max(frac * FaderTrackH, 4'f32)
        fillY = FaderTrackBottom - fillH
        thumbW = min(colRect.w - 12'f32, 42'f32)
        thumbH = 14'f32
        thumbX = colRect.x + floor((colRect.w - thumbW) * 0.5'f32)
        thumbY = clamp(FaderTrackBottom - frac * FaderTrackH - thumbH * 0.5'f32,
          FaderTrackTop - 4'f32, FaderTrackBottom - thumbH + 4'f32)
      ctx.fillStyle = if dragging: ColorCursorActive else: ColorAccent
      ctx.fillRoundedRect(rect(trackX, fillY, trackW, fillH), 7'f32)
      ctx.fillStyle = if dragging: ColorCursorActive else: ColorAccentStrong
      ctx.fillRoundedRect(rect(thumbX, thumbY, thumbW, thumbH), 5'f32)

    let
      pctText = if level.known: $level.percent & "%" else: "--"
      pctFont = ui.makeFont(13'f32, if dragging: ColorCursorActive else: ColorMuted)
    ui.canvas.fillText(pctFont, pctText,
      transform = translate(vec2(colRect.x + 2'f32, FaderTrackBottom + 8'f32)),
      bounds = vec2(colRect.w - 4'f32, 26'f32), hAlign = CenterAlign, vAlign = MiddleAlign)

  # Right section: 15 Stream Deck graphical buttons.
  let deckBox = rect(DeckBoxX, BodyTop, DeckBoxW, BodyHeight)
  ctx.fillStyle = ColorSectionBg
  ctx.fillRoundedRect(deckBox, 12'f32)
  ctx.strokeStyle = ColorSectionBorder
  ctx.lineWidth = 1.5'f32
  ctx.strokeRoundedRect(deckBox, 12'f32)

  for index in 0..<DeckKeyCount:
    let
      bounds = deckTileRect(index)
      hovered = ui.hover.kind == vhDeckKey and ui.hover.index == index + 1
      lit = deckLit[index]
    ctx.fillStyle =
      if lit: ColorTileActive
      elif hovered: ColorTileHover
      else: ColorTileBg
    ctx.fillRoundedRect(bounds, 12'f32)
    let tileImg = ui.loadTileImage(deckPaths[index])
    if not tileImg.isNil:
      let
        inset = 5'f32
        inner = bounds.w - inset * 2
        sx = inner / tileImg.width.float32
        sy = inner / tileImg.height.float32
      ui.canvas.draw(tileImg, translate(vec2(bounds.x + inset, bounds.y + inset)) * scale(vec2(sx, sy)))
    else:
      let numFont = ui.makeFont(24'f32, if lit: ColorTextDark else: ColorMuted)
      ui.canvas.fillText(numFont, $(index + 1),
        transform = translate(vec2(bounds.x, bounds.y)),
        bounds = vec2(bounds.w, bounds.h), hAlign = CenterAlign, vAlign = MiddleAlign)
    if hovered or lit:
      ctx.strokeStyle = if lit: ColorCursorActive else: ColorAccentStrong
      ctx.lineWidth = 3.0'f32
      ctx.strokeRoundedRect(bounds, 12'f32)
    else:
      ctx.strokeStyle = ColorSectionBorder
      ctx.lineWidth = 1.5'f32
      ctx.strokeRoundedRect(bounds, 12'f32)

  # Inline laser cursor reticle is drawn only for static PNG smoke previews; live VR uses cursorOv.
  if drawInlineCursor and ui.cursorValid:
    let
      pos = vec2(ui.cursorX, ui.cursorY)
      radius = if ui.triggerHeld: 9.0'f32 else: 7.0'f32
    ctx.fillStyle = ColorCursorOuter
    ctx.fillCircle(circle(pos, radius + 3.0'f32))
    ctx.fillStyle = if ui.triggerHeld: ColorCursorActive else: ColorCursorInner
    ctx.fillCircle(circle(pos, radius))

  true
