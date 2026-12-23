import
  std/[math, unittest],
  vmath,
  ../src/[observers, vr_openvr, vr_panel_math, vr_ui]

suite "VR wrist panel math":
  test "all wrist orientations form right-handed orthonormal bases":
    for side in WristSide:
      let panel = matrixToPanelPose(wristLocalTransform(side))
      check abs(panel.right.length - 1.0'f32) < 1e-4'f32
      check abs(panel.up.length - 1.0'f32) < 1e-4'f32
      check abs(panel.normal.length - 1.0'f32) < 1e-4'f32
      check abs(dot(panel.right, panel.up)) < 1e-4'f32
      check abs(dot(panel.right, panel.normal)) < 1e-4'f32
      check abs(dot(panel.up, panel.normal)) < 1e-4'f32
      let crossed = cross(panel.right, panel.up)
      check (crossed - panel.normal).length < 1e-4'f32

  test "outer wrist is coplanar, rotation-aligned, and cleanly above WayVR's watch":
    let
      outer = matrixToPanelPose(wristLocalTransform(wsLeftOuter))
      inner = matrixToPanelPose(wristLocalTransform(wsLeftInner))
      watch = matrixToPanelPose(wayvrWatchLocalTransform())
      delta = outer.center - watch.center
    check dot(outer.normal, inner.normal) < -0.99'f32
    check dot(outer.right, watch.right) > 0.9999'f32
    check dot(outer.up, watch.up) > 0.9999'f32
    check dot(outer.normal, watch.normal) > 0.9999'f32
    check abs(dot(delta, watch.normal)) < 1e-4'f32
    check abs(dot(delta, watch.right)) < 1e-4'f32
    check abs(dot(delta, watch.up) - KnobbyAboveWatchOffsetM) < 1e-4'f32

  test "angle fade shows panel when facing headset and hides when turned away":
    let
      panel = makePinnedPanelPose(vec3(0.0'f32, 1.3'f32, -0.5'f32), VrDevicePose(
        valid: true, connected: true,
        pos: vec3(0.0'f32, 1.4'f32, 0.0'f32),
        right: vec3(1.0'f32, 0.0'f32, 0.0'f32),
        up: vec3(0.0'f32, 1.0'f32, 0.0'f32),
        forward: vec3(0.0'f32, 0.0'f32, -1.0'f32)
      ))
      lookingAt = VrDevicePose(
        valid: true, connected: true,
        pos: vec3(0.0'f32, 1.4'f32, 0.0'f32),
        right: vec3(1.0'f32, 0.0'f32, 0.0'f32),
        up: vec3(0.0'f32, 1.0'f32, 0.0'f32),
        forward: vec3(0.0'f32, -0.15'f32, -0.98'f32)
      )
      lookingAway = VrDevicePose(
        valid: true, connected: true,
        pos: vec3(0.0'f32, 1.4'f32, 0.0'f32),
        right: vec3(-1.0'f32, 0.0'f32, 0.0'f32),
        up: vec3(0.0'f32, 1.0'f32, 0.0'f32),
        forward: vec3(0.0'f32, 0.0'f32, 1.0'f32)
      )
    check computeWristFadeAlpha(panel, lookingAt, pinned = false, forceVisible = false) > 0.9'f32
    check computeWristFadeAlpha(panel, lookingAway, pinned = false, forceVisible = false) == 0.0'f32
    check computeWristFadeAlpha(panel, lookingAway, pinned = true, forceVisible = false) == 1.0'f32
    check computeWristFadeAlpha(panel, lookingAway, pinned = false, forceVisible = true) == 1.0'f32

  test "ray intersection maps front hits to top-down UV and rejects back hits":
    let panel = matrixToPanelPose(makeBasisMatrix(
      vec3(0.0'f32, 1.0'f32, -1.0'f32),
      vec3(1.0'f32, 0.0'f32, 0.0'f32),
      vec3(0.0'f32, 1.0'f32, 0.0'f32),
      vec3(0.0'f32, 0.0'f32, 1.0'f32)
    ))
    let centerHit = intersectPanelRay(vec3(0.0'f32, 1.0'f32, 0.0'f32), vec3(0.0'f32, 0.0'f32, -1.0'f32),
      panel, widthM = 0.40'f32)
    check centerHit.hit
    check centerHit.inBounds
    check abs(centerHit.u - 0.5'f32) < 1e-4'f32
    check abs(centerHit.v - 0.5'f32) < 1e-4'f32

    let backHit = intersectPanelRay(vec3(0.0'f32, 1.0'f32, -2.0'f32), vec3(0.0'f32, 0.0'f32, 1.0'f32),
      panel, widthM = 0.40'f32)
    check not backHit.hit

  test "ergonomic aim ray pitches down from controller forward and laser beam faces HMD":
    let pose = VrDevicePose(
      valid: true, connected: true,
      pos: vec3(0.2'f32, 1.1'f32, -0.3'f32),
      right: vec3(1.0'f32, 0.0'f32, 0.0'f32),
      up: vec3(0.0'f32, 1.0'f32, 0.0'f32),
      forward: vec3(0.0'f32, 0.0'f32, -1.0'f32)
    )
    let (origin, dir) = controllerAimRay(pose)
    check abs(dir.length - 1.0'f32) < 1e-4'f32
    check dir.y < -0.45'f32
    check (origin - pose.pos).length > 0.02'f32

    let (laserMat, laserW) = makeLaserBeamTransform(
      vec3(0.2'f32, 1.1'f32, -0.3'f32),
      vec3(-0.1'f32, 1.1'f32, -0.4'f32),
      vec3(0.0'f32, 1.6'f32, 0.0'f32)
    )
    let beam = matrixToPanelPose(laserMat)
    check laserW > 0.01'f32
    check (cross(beam.right, beam.up) - beam.normal).length < 1e-4'f32
    check dot(beam.normal, normalize(vec3(0.0'f32, 1.6'f32, 0.0'f32) - beam.center)) > 0.8'f32

suite "VR UI hit testing and rendering":
  test "left mixer buttons, middle faders, right Deck keys, and header pills all work simultaneously":
    let ui = newVrUi(wsLeftOuter)
    # Verify spatial ordering: mixer (left) < faders (middle) < Stream Deck (right).
    check mixerTileRect(0, 3).x + mixerTileRect(0, 3).w < faderColumnRect(0).x
    check faderColumnRect(3).x + faderColumnRect(3).w < deckTileRect(0).x

    # Click a regular MIDI mixer button on the left (row 0, col 0 == note 12).
    let mixerRect = mixerTileRect(0, 0)
    let mixerHit = RayHit(
      hit: true, inBounds: true, distance: 0.4'f32,
      u: (mixerRect.x + mixerRect.w * 0.5'f32) / CanvasWidth.float32,
      v: (mixerRect.y + mixerRect.h * 0.5'f32) / CanvasHeight.float32
    )
    let mixerEv = ui.updatePointer(mixerHit, triggerDown = true, timeMs = 50)
    check mixerEv.kind == veMixerButton
    check mixerEv.index == 12
    discard ui.updatePointer(mixerHit, triggerDown = false, timeMs = 70)

    # Click a Stream Deck key on the right.
    let tile = deckTileRect(6)
    let hit = RayHit(
      hit: true, inBounds: true, distance: 0.4'f32,
      u: (tile.x + tile.w * 0.5'f32) / CanvasWidth.float32,
      v: (tile.y + tile.h * 0.5'f32) / CanvasHeight.float32
    )
    let ev = ui.updatePointer(hit, triggerDown = true, timeMs = 100)
    check ev.kind == veDeckKey
    check ev.index == 7

    # Holding trigger does not re-fire the same button.
    let heldEv = ui.updatePointer(hit, triggerDown = true, timeMs = 120)
    check heldEv.kind == veNone
    discard ui.updatePointer(hit, triggerDown = false, timeMs = 140)

    # Clicking SIDE cycles wrist orientation.
    let sideRect = sidePillRect()
    let sideHit = RayHit(
      hit: true, inBounds: true, distance: 0.4'f32,
      u: (sideRect.x + sideRect.w * 0.5'f32) / CanvasWidth.float32,
      v: (sideRect.y + sideRect.h * 0.5'f32) / CanvasHeight.float32
    )
    let sideEv = ui.updatePointer(sideHit, triggerDown = true, timeMs = 200)
    check sideEv.kind == veSideCycle
    check ui.side == wsLeftInner
    discard ui.updatePointer(sideHit, triggerDown = false, timeMs = 220)

    # Dragging fader 0 in the middle emits MIDI values and releases cleanly.
    let col = faderColumnRect(0)
    let topHit = RayHit(
      hit: true, inBounds: true, distance: 0.4'f32,
      u: (col.x + col.w * 0.5'f32) / CanvasWidth.float32,
      v: (col.y + 42.0'f32) / CanvasHeight.float32
    )
    let faderStart = ui.updatePointer(topHit, triggerDown = true, timeMs = 300)
    check faderStart.kind == veFader
    check faderStart.index == 0
    check faderStart.value == 127
    check ui.draggingFader == 0

    let botHit = RayHit(
      hit: true, inBounds: true, distance: 0.4'f32,
      u: (col.x + col.w * 0.5'f32) / CanvasWidth.float32,
      v: (col.y + col.h - 20.0'f32) / CanvasHeight.float32
    )
    let faderDrag = ui.updatePointer(botHit, triggerDown = true, timeMs = 340)
    check faderDrag.kind == veFader
    check faderDrag.value == 0
    discard ui.updatePointer(botHit, triggerDown = false, timeMs = 360)
    check ui.draggingFader == -1

  test "headless Pixie render produces non-empty RGBA canvas and ignores live cursor motion":
    let
      ui = newVrUi(wsLeftOuter)
      state = previewState()
    check ui.renderFrame(state, timeMs = 500, force = true)
    check not ui.renderFrame(state, timeMs = 500, force = false)
    let tile = deckTileRect(6)
    let hitA = RayHit(
      hit: true, inBounds: true, distance: 0.4'f32,
      u: (tile.x + 12.0'f32) / CanvasWidth.float32,
      v: (tile.y + 12.0'f32) / CanvasHeight.float32
    )
    let hitB = RayHit(
      hit: true, inBounds: true, distance: 0.4'f32,
      u: (tile.x + 60.0'f32) / CanvasWidth.float32,
      v: (tile.y + 60.0'f32) / CanvasHeight.float32
    )
    discard ui.updatePointer(hitA, triggerDown = false, timeMs = 520)
    check ui.renderFrame(state, timeMs = 520, force = false)
    # Moving cursor within the same tile must not redraw the panel or spam SetOverlayRaw.
    discard ui.updatePointer(hitB, triggerDown = false, timeMs = 540)
    check not ui.renderFrame(state, timeMs = 540, force = false)
    var opaquePixels = 0
    for pixel in ui.canvas.data:
      if pixel.a > 200'u8:
        inc opaquePixels
    check opaquePixels > (CanvasWidth * CanvasHeight) div 2
