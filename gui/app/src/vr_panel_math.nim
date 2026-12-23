import
  std/[math, strutils],
  vmath,
  ./vr_openvr

type
  WristSide* = enum
    wsLeftOuter = "outer"
    wsLeftInner = "inner"
    wsLeftTop = "top"
    wsLeftBottom = "bottom"
    wsRightOuter = "right"

  PanelPose* = object
    matrix*: OvrMatrix34
    center*: Vec3
    right*: Vec3
    up*: Vec3
    normal*: Vec3

  RayHit* = object
    hit*: bool
    inBounds*: bool
    distance*: float32
    u*: float32
    v*: float32

const
  WristPanelWidthM* = 0.35'f32
  PinnedPanelWidthM* = 0.68'f32
  PanelAspect* = 1440.0'f32 / 540.0'f32
  PanelFadeStartDot* = 0.48'f32
  PanelFadeFullDot* = 0.72'f32
  GazeFadeStartDot* = 0.45'f32
  GazeFadeFullDot* = 0.70'f32
  WristMaxViewDistM* = 1.25'f32
  RayMinDistM* = 0.02'f32
  RayMaxDistM* = 2.60'f32
  DragMarginUv* = 0.25'f32
  TriggerPressThreshold* = 0.55'f32
  TriggerReleaseThreshold* = 0.35'f32
  AimPitchDownRad* = 37.4'f32 * PI.float32 / 180.0'f32
  AimOriginForwardOffsetM* = 0.035'f32
  WayvrTipOriginLeft* = vec3(0.016694'f32, -0.02522'f32, 0.024687'f32)
  WayvrTipPitchRad* = -37.4'f32 * PI.float32 / 180.0'f32
  WayvrWatchPosInTip* = vec3(-0.030'f32, -0.010'f32, 0.125'f32)
  KnobbyAboveWatchOffsetM* = 0.128'f32
  LaserTextureAspect* = 16.0'f32
  LaserGuideLengthM* = 0.52'f32
  LaserGuideConeDot* = 0.15'f32

proc parseWristSide*(value: string): WristSide =
  ## Parse a saved or CLI wrist side name, defaulting to left outer wrist below WayVR's watch.
  case value.strip().toLowerAscii()
  of "outer", "left-outer": wsLeftOuter
  of "inner", "left-inner": wsLeftInner
  of "top", "left-top": wsLeftTop
  of "bottom", "left-bottom": wsLeftBottom
  of "right", "right-outer": wsRightOuter
  else: wsLeftOuter

proc nextWristSide*(side: WristSide): WristSide =
  ## Cycle through wrist mount orientations so the user can adjust placement live in VR.
  case side
  of wsLeftOuter: wsLeftInner
  of wsLeftInner: wsLeftTop
  of wsLeftTop: wsLeftBottom
  of wsLeftBottom: wsRightOuter
  of wsRightOuter: wsLeftOuter

proc wristSideLabel*(side: WristSide): string =
  ## Return a short UI badge label describing the active wrist orientation.
  case side
  of wsLeftOuter: "L-OUTER"
  of wsLeftInner: "L-INNER"
  of wsLeftTop: "L-TOP"
  of wsLeftBottom: "L-PALM"
  of wsRightOuter: "R-OUTER"

proc usesRightMount*(side: WristSide): bool =
  ## Report whether this wrist preset attaches to the right hand instead of the left hand.
  side == wsRightOuter

proc makeBasisMatrix*(pos, rightAxis, upAxis, normalAxis: Vec3): OvrMatrix34 =
  ## Build a right-handed 3x4 OpenVR transform from orthonormal axes and origin.
  let
    r = normalize(rightAxis)
    u = normalize(upAxis)
    n = normalize(normalAxis)
  result.m[0] = [r.x, u.x, n.x, pos.x]
  result.m[1] = [r.y, u.y, n.y, pos.y]
  result.m[2] = [r.z, u.z, n.z, pos.z]

proc poseToMatrix*(pose: VrDevicePose): OvrMatrix34 =
  ## Convert a tracked device pose back into its 3x4 OpenVR world transform.
  makeBasisMatrix(pose.pos, pose.right, pose.up, -pose.forward)

proc composeMatrix*(a, b: OvrMatrix34): OvrMatrix34 =
  ## Multiply two 3x4 rigid OpenVR transforms (A * B).
  for r in 0..2:
    for c in 0..2:
      result.m[r][c] =
        a.m[r][0] * b.m[0][c] +
        a.m[r][1] * b.m[1][c] +
        a.m[r][2] * b.m[2][c]
    result.m[r][3] =
      a.m[r][0] * b.m[0][3] +
      a.m[r][1] * b.m[1][3] +
      a.m[r][2] * b.m[2][3] +
      a.m[r][3]

proc matrixToPanelPose*(mat: OvrMatrix34): PanelPose =
  ## Extract world-space center, right, up, and front normal vectors from an overlay transform.
  PanelPose(
    matrix: mat,
    center: vec3(mat.m[0][3], mat.m[1][3], mat.m[2][3]),
    right: normalize(vec3(mat.m[0][0], mat.m[1][0], mat.m[2][0])),
    up: normalize(vec3(mat.m[0][1], mat.m[1][1], mat.m[2][1])),
    normal: normalize(vec3(mat.m[0][2], mat.m[1][2], mat.m[2][2]))
  )

proc makeRotXMatrix*(angleRad: float32, pos = vec3(0.0'f32, 0.0'f32, 0.0'f32)): OvrMatrix34 =
  ## Build a right-handed 3x4 OpenVR transform rotating by angleRad around local +X at pos.
  let
    c = cos(angleRad)
    s = sin(angleRad)
  result.m[0] = [1.0'f32, 0.0'f32, 0.0'f32, pos.x]
  result.m[1] = [0.0'f32, c, -s, pos.y]
  result.m[2] = [0.0'f32, s, c, pos.z]

proc wayvrWatchLocalTransform*(): OvrMatrix34 =
  ## Return WayVR's default left-hand wrist watch transform in raw OpenVR left-controller space.
  ## WayVR attaches WATCH_POS/WATCH_ROT to /user/hand/left/pose/tip (pitched -37.4 deg on Quest Touch Plus).
  let
    tipInCtrl = makeRotXMatrix(WayvrTipPitchRad, WayvrTipOriginLeft)
    watchInTip = makeBasisMatrix(
      WayvrWatchPosInTip,
      vec3(0.0'f32, 0.0'f32, -1.0'f32),
      vec3(0.0'f32, -1.0'f32, 0.0'f32),
      vec3(-1.0'f32, 0.0'f32, 0.0'f32)
    )
  composeMatrix(tipInCtrl, watchInTip)

proc wristLocalTransform*(side: WristSide): OvrMatrix34 =
  ## Build the controller-relative transform placing Knobby aligned cleanly above WayVR's watch.
  ## Each orientation forms a right-handed basis where cross(right, up) == normal (+Z).
  case side
  of wsLeftOuter:
    # Coplanar and rotation-aligned with WayVR's left wrist watch, stacked cleanly above it along +watchUp.
    let
      tipInCtrl = makeRotXMatrix(WayvrTipPitchRad, WayvrTipOriginLeft)
      knobbyPosInTip = WayvrWatchPosInTip + vec3(0.0'f32, -KnobbyAboveWatchOffsetM, 0.0'f32)
      knobbyInTip = makeBasisMatrix(
        knobbyPosInTip,
        vec3(0.0'f32, 0.0'f32, -1.0'f32),
        vec3(0.0'f32, -1.0'f32, 0.0'f32),
        vec3(-1.0'f32, 0.0'f32, 0.0'f32)
      )
    composeMatrix(tipInCtrl, knobbyInTip)
  of wsLeftInner:
    makeBasisMatrix(
      vec3(0.085'f32, 0.020'f32, 0.095'f32),
      vec3(0.0'f32, 0.0'f32, -1.0'f32),
      vec3(0.0'f32, 1.0'f32, 0.0'f32),
      vec3(1.0'f32, 0.0'f32, 0.0'f32)
    )
  of wsLeftTop:
    makeBasisMatrix(
      vec3(0.0'f32, 0.105'f32, 0.095'f32),
      vec3(0.0'f32, 0.0'f32, -1.0'f32),
      vec3(-1.0'f32, 0.0'f32, 0.0'f32),
      vec3(0.0'f32, 1.0'f32, 0.0'f32)
    )
  of wsLeftBottom:
    makeBasisMatrix(
      vec3(0.0'f32, -0.105'f32, 0.095'f32),
      vec3(0.0'f32, 0.0'f32, -1.0'f32),
      vec3(1.0'f32, 0.0'f32, 0.0'f32),
      vec3(0.0'f32, -1.0'f32, 0.0'f32)
    )
  of wsRightOuter:
    makeBasisMatrix(
      vec3(0.085'f32, -0.020'f32, 0.095'f32),
      vec3(0.0'f32, 0.0'f32, 1.0'f32),
      vec3(0.0'f32, -1.0'f32, 0.0'f32),
      vec3(1.0'f32, 0.0'f32, 0.0'f32)
    )

proc wristWorldPanelPose*(controllerPose: VrDevicePose, side: WristSide): PanelPose =
  ## Compute the world-space panel pose for a wrist-mounted overlay.
  matrixToPanelPose(composeMatrix(poseToMatrix(controllerPose), wristLocalTransform(side)))

proc makePinnedPanelPose*(center: Vec3, hmd: VrDevicePose): PanelPose =
  ## Place an upright floating panel at `center` facing toward the headset without roll.
  var normal = vec3(0.0'f32, 0.0'f32, 1.0'f32)
  if hmd.valid:
    let toHmd = hmd.pos - center
    if toHmd.length > 0.05'f32:
      normal = normalize(toHmd)
  let worldUp = vec3(0.0'f32, 1.0'f32, 0.0'f32)
  var rightAxis = cross(worldUp, normal)
  if rightAxis.length < 0.05'f32:
    rightAxis = vec3(1.0'f32, 0.0'f32, 0.0'f32)
  else:
    rightAxis = normalize(rightAxis)
  let upAxis = normalize(cross(normal, rightAxis))
  matrixToPanelPose(makeBasisMatrix(center, rightAxis, upAxis, normal))

proc smoothstep(edge0, edge1, x: float32): float32 =
  ## Evaluate a clamped cubic Hermite ramp between edge0 and edge1.
  let t = clamp((x - edge0) / max(edge1 - edge0, 1e-5'f32), 0.0'f32, 1.0'f32)
  t * t * (3.0'f32 - 2.0'f32 * t)

proc computeWristFadeAlpha*(panel: PanelPose, hmd: VrDevicePose, pinned, forceVisible: bool): float32 =
  ## Fade a wrist-mounted panel in smoothly only when its front face turns toward the headset.
  if pinned or forceVisible:
    return 1.0'f32
  if not hmd.valid:
    return 0.0'f32
  let
    toHmd = hmd.pos - panel.center
    dist = toHmd.length
  if dist < 0.08'f32 or dist > WristMaxViewDistM:
    return 0.0'f32
  let
    toHmdDir = toHmd / dist
    panelDot = dot(panel.normal, toHmdDir)
    gazeDot =
      if hmd.forward.length > 0.1'f32: dot(normalize(hmd.forward), -toHmdDir)
      else: 1.0'f32
    panelFade = smoothstep(PanelFadeStartDot, PanelFadeFullDot, panelDot)
    gazeFade = smoothstep(GazeFadeStartDot, GazeFadeFullDot, gazeDot)
  panelFade * gazeFade

proc intersectPanelRay*(
  rayOrigin, rayDir: Vec3,
  panel: PanelPose,
  widthM: float32,
  aspect = PanelAspect,
  allowMargin = false
): RayHit =
  ## Intersect a controller pointer ray with the front face of the panel quad.
  ## Returns top-down UV coordinates where (0, 0) is top-left and (1, 1) is bottom-right.
  if rayDir.length < 0.05'f32 or widthM <= 0.01'f32:
    return
  let
    dir = normalize(rayDir)
    denom = dot(dir, panel.normal)
  if denom >= -0.05'f32:
    return
  let t = dot(panel.center - rayOrigin, panel.normal) / denom
  if t < RayMinDistM or t > RayMaxDistM:
    return
  let
    heightM = widthM / aspect
    hitPos = rayOrigin + dir * t
    rel = hitPos - panel.center
    u = dot(rel, panel.right) / widthM + 0.5'f32
    v = 0.5'f32 - dot(rel, panel.up) / heightM
    margin = if allowMargin: DragMarginUv else: 0.0'f32
  result.distance = t
  result.u = u
  result.v = v
  result.inBounds = u >= 0.0'f32 and u <= 1.0'f32 and v >= 0.0'f32 and v <= 1.0'f32
  result.hit = u >= -margin and u <= 1.0'f32 + margin and v >= -margin and v <= 1.0'f32 + margin

proc controllerAimRay*(pose: VrDevicePose): tuple[origin, dir: Vec3] =
  ## Compute a natural ergonomic laser pointer ray pitched downward from OpenVR's grip forward axis.
  let
    fwd = normalize(pose.forward)
    upAxis = normalize(pose.up)
    aimDir = normalize(fwd * cos(AimPitchDownRad) - upAxis * sin(AimPitchDownRad))
  (pose.pos + aimDir * AimOriginForwardOffsetM, aimDir)

proc makeCursorTransform*(hitPos: Vec3, panel: PanelPose): OvrMatrix34 =
  ## Place a flat reticle overlay 2mm in front of the panel surface at the exact ray hit point.
  makeBasisMatrix(hitPos + panel.normal * 0.002'f32, panel.right, panel.up, panel.normal)

proc makeLaserBeamTransform*(startPos, endPos, hmdPos: Vec3): tuple[matrix: OvrMatrix34, widthM: float32] =
  ## Build a billboarded 3D laser beam overlay quad spanning startPos to endPos facing the headset.
  let
    delta = endPos - startPos
    lengthM = max(delta.length, 0.02'f32)
    beamDir = delta / lengthM
    midPos = (startPos + endPos) * 0.5'f32
    toHmd = hmdPos - midPos
    viewDir = if toHmd.length > 0.05'f32: normalize(toHmd) else: vec3(0.0'f32, 0.0'f32, 1.0'f32)
  var rightAxis = cross(beamDir, viewDir)
  if rightAxis.length < 0.05'f32:
    rightAxis = cross(beamDir, vec3(0.0'f32, 1.0'f32, 0.0'f32))
  if rightAxis.length < 0.05'f32:
    rightAxis = vec3(1.0'f32, 0.0'f32, 0.0'f32)
  rightAxis = normalize(rightAxis)
  let normalAxis = normalize(cross(rightAxis, beamDir))
  (makeBasisMatrix(midPos, rightAxis, beamDir, normalAxis), lengthM / LaserTextureAspect)

proc triggerState*(input: VrControllerInput, wasDown: bool): bool =
  ## Apply hysteresis to the controller analog trigger, digital trigger, or primary A/X click button.
  if input.isButtonDown(OvrButtonTrigger) or input.isButtonDown(OvrButtonA):
    return true
  if wasDown:
    input.trigger >= TriggerReleaseThreshold
  else:
    input.trigger >= TriggerPressThreshold
