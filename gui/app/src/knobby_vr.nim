import
  std/[atomics, json, locks, math, os, posix],
  opengl, pixie, vmath, windy,
  knobby/[actions, button_client, button_runtime, ipc, status],
  ./[observers, vr_openvr, vr_panel_math, vr_ui]

type
  VrActionKind = enum
    vaDeckKey
    vaMixerButton
    vaFader

  VrAction = object
    kind: VrActionKind
    index: int
    value: int

const
  OverlayKey = "dev.monofuel.knobby.vr"
  OverlayName = "Knobby"
  LaserOverlayKey = "dev.monofuel.knobby.vr.laser"
  LaserOverlayName = "Knobby Laser"
  CursorOverlayKey = "dev.monofuel.knobby.vr.cursor"
  CursorOverlayName = "Knobby Cursor"
  SteamVrWaitPollMs = 500
  SteamVrAttachDelayMs = 1500
  SteamVrRetryMs = 2000
  HiddenSleepMs = 28
  FrameWaitTimeoutMs = 20'u32
  FaderSendIntervalMs = 40'i64
  PanelUploadMinIntervalMs = 33'i64
  VisibleAlphaThreshold = 0.05'f32
  CurvatureWrist = 0.05'f32
  CurvaturePinned = 0.12'f32
  CursorWidthIdleM = 0.013'f32
  CursorWidthActiveM = 0.018'f32
  VrConfigFilename = "vr.json"

var
  interrupted: Atomic[bool]
  actionWorkerStop: Atomic[bool]
  actionLock: Lock
  actionCond: Cond
  pendingButtons: seq[VrAction]
  pendingFaders: array[4, int] = [-1, -1, -1, -1]
  actionThread: Thread[void]

initLock(actionLock)
initCond(actionCond)

proc requestStop() {.noconv.} =
  ## Ask the main VR loop to shut down cleanly on SIGINT or SIGTERM.
  interrupted.store(true)

proc vrConfigPath(): string =
  ## Locate Knobby's persistent VR overlay preferences under XDG_CONFIG_HOME.
  let root = getEnv("XDG_CONFIG_HOME")
  let base = if root.len > 0: root else: getHomeDir() / ".config"
  base / "knobby" / VrConfigFilename

proc loadSavedSide(): WristSide =
  ## Load the user's saved wrist mount orientation, defaulting to left outer wrist below WayVR's watch.
  let path = vrConfigPath()
  if not fileExists(path):
    return wsLeftOuter
  try:
    let node = parseFile(path)
    parseWristSide(node{"side"}.getStr())
  except CatchableError:
    wsLeftOuter

proc saveSide(side: WristSide) =
  ## Atomically persist the selected wrist orientation for future VR sessions.
  let path = vrConfigPath()
  try:
    createDir(path.parentDir())
    let tmp = path & ".tmp"
    writeFile(tmp, $(%*{"side": $side}) & "\n")
    moveFile(tmp, path)
  except CatchableError as error:
    stderr.writeLine("Knobby VR: failed saving preferences: " & error.msg)

proc enqueueVrAction(action: VrAction) =
  ## Queue a VR button press or coalesced fader move off the render thread.
  {.cast(gcsafe).}:
    withLock actionLock:
      case action.kind
      of vaDeckKey, vaMixerButton:
        if pendingButtons.len < 32:
          pendingButtons.add(action)
      of vaFader:
        if action.index in 0..3:
          pendingFaders[action.index] = action.value
      signal(actionCond)

proc sendVrAction(action: VrAction) =
  ## Deliver one virtual input request to the running Knobby daemon over daemon.sock.
  try:
    case action.kind
    of vaDeckKey:
      discard requestConfig(InputDeckRequest, %*{"key": action.index}, timeoutMs = 1500)
    of vaMixerButton:
      discard requestConfig(InputMixerRequest, %*{"note": action.index}, timeoutMs = 1500)
    of vaFader:
      discard requestConfig(InputFaderRequest, %*{"index": action.index, "value": action.value}, timeoutMs = 1500)
  except CatchableError as error:
    stderr.writeLine("Knobby VR input failed: " & error.msg)

proc actionLoop() {.thread.} =
  ## Dispatch queued VR button presses and rate-limited fader moves without stalling SteamVR frames.
  var lastFaderSentMs: array[4, int64]
  while not actionWorkerStop.load():
    var
      buttons: seq[VrAction]
      faders: array[4, int] = [-1, -1, -1, -1]
    {.cast(gcsafe).}:
      withLock actionLock:
        while not actionWorkerStop.load() and pendingButtons.len == 0 and
            pendingFaders == [-1, -1, -1, -1]:
          wait(actionCond, actionLock)
        buttons = move(pendingButtons)
        pendingButtons = @[]
        faders = pendingFaders
        pendingFaders = [-1, -1, -1, -1]
    for btn in buttons:
      sendVrAction(btn)
    let now = monotonicMs()
    var requeued = false
    for index in 0..3:
      if faders[index] >= 0:
        if now - lastFaderSentMs[index] >= FaderSendIntervalMs or faders[index] in [0, 127]:
          sendVrAction(VrAction(kind: vaFader, index: index, value: faders[index]))
          lastFaderSentMs[index] = monotonicMs()
        else:
          {.cast(gcsafe).}:
            withLock actionLock:
              if pendingFaders[index] < 0:
                pendingFaders[index] = faders[index]
          requeued = true
    if requeued and not actionWorkerStop.load():
      sleep(15)

proc startActionWorker() =
  ## Start the background daemon-input sender thread.
  actionWorkerStop.store(false)
  createThread(actionThread, actionLoop)

proc stopActionWorker() =
  ## Wake and join the background daemon-input sender thread.
  actionWorkerStop.store(true)
  {.cast(gcsafe).}:
    withLock actionLock:
      signal(actionCond)
  joinThread(actionThread)

proc sleepInterruptible(ms: int) =
  ## Sleep in short slices so SIGINT/SIGTERM stops the daemon promptly.
  var remaining = ms
  while remaining > 0 and not interrupted.load():
    let step = min(remaining, 50)
    sleep(step)
    remaining -= step

proc selectPointerRay(
  tracked: VrTrackedSnapshot,
  panel: PanelPose,
  side: WristSide,
  pinned: bool,
  widthM: float32,
  allowMargin: bool
): tuple[hit: RayHit, input: VrControllerInput, rayOrigin, rayDir: Vec3, hasRay: bool] =
  ## Select the opposite hand's ergonomic aim ray on the wrist, or whichever hand points at a pinned panel.
  if not pinned:
    let
      ptrPose = if side.usesRightMount(): tracked.leftPose else: tracked.rightPose
      ptrInput = if side.usesRightMount(): tracked.leftInput else: tracked.rightInput
    if ptrPose.valid:
      let (origin, dir) = controllerAimRay(ptrPose)
      return (intersectPanelRay(origin, dir, panel, widthM, allowMargin = allowMargin),
        ptrInput, origin, dir, true)
    return (RayHit(), ptrInput, vec3(0, 0, 0), vec3(0, 0, -1), false)

  var
    rightHit, leftHit: RayHit
    rOrig, rDir, lOrig, lDir: Vec3
  if tracked.rightPose.valid:
    (rOrig, rDir) = controllerAimRay(tracked.rightPose)
    rightHit = intersectPanelRay(rOrig, rDir, panel, widthM, allowMargin = allowMargin)
  if tracked.leftPose.valid:
    (lOrig, lDir) = controllerAimRay(tracked.leftPose)
    leftHit = intersectPanelRay(lOrig, lDir, panel, widthM, allowMargin = allowMargin)
  if rightHit.inBounds:
    return (rightHit, tracked.rightInput, rOrig, rDir, true)
  if leftHit.inBounds:
    return (leftHit, tracked.leftInput, lOrig, lDir, true)
  if rightHit.hit:
    return (rightHit, tracked.rightInput, rOrig, rDir, true)
  if leftHit.hit:
    return (leftHit, tracked.leftInput, lOrig, lDir, true)
  if tracked.rightPose.valid:
    return (RayHit(), tracked.rightInput, rOrig, rDir, true)
  if tracked.leftPose.valid:
    return (RayHit(), tracked.leftInput, lOrig, lDir, true)
  (RayHit(), tracked.rightInput, vec3(0, 0, 0), vec3(0, 0, -1), false)

proc createGlTexture(width, height: int32, pixels: pointer): GLuint =
  ## Allocate one RGBA8 OpenGL 2D texture and upload initial top-down pixel data.
  glGenTextures(1, addr result)
  glBindTexture(GL_TEXTURE_2D, result)
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR.GLint)
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR.GLint)
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE.GLint)
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE.GLint)
  glPixelStorei(GL_UNPACK_ALIGNMENT, 1)
  glTexImage2D(
    GL_TEXTURE_2D, 0, GL_RGBA8.GLint,
    GLsizei(width), GLsizei(height),
    0, GL_RGBA, GL_UNSIGNED_BYTE, pixels
  )
  glBindTexture(GL_TEXTURE_2D, 0)

proc updateGlTexture(texId: GLuint, width, height: int32, pixels: pointer) =
  ## Update an existing OpenGL 2D texture in place without reallocating GPU or IPC buffers.
  glBindTexture(GL_TEXTURE_2D, texId)
  glPixelStorei(GL_UNPACK_ALIGNMENT, 1)
  glTexSubImage2D(
    GL_TEXTURE_2D, 0, 0, 0,
    GLsizei(width), GLsizei(height),
    GL_RGBA, GL_UNSIGNED_BYTE, pixels
  )
  glBindTexture(GL_TEXTURE_2D, 0)
  glFlush()

proc runSteamVrSession(ui: VrUi, once: bool) =
  ## Own one active SteamVR overlay session using persistent ping-pong OpenGL textures.
  let window = newWindow(
    "Knobby VR",
    ivec2(16, 16),
    style = WindowStyle.Undecorated,
    visible = false,
    vsync = false,
    msaa = msaaDisabled
  )
  defer: window.close()
  makeContextCurrent(window)
  loadExtensions()

  let ctx = initVrOverlay()
  defer: ctx.shutdown()

  let ov = ctx.createOverlay(OverlayKey, OverlayName)
  defer: ov.destroy()

  let laserOv = ctx.createOverlay(LaserOverlayKey, LaserOverlayName)
  defer: laserOv.destroy()

  let cursorOv = ctx.createOverlay(CursorOverlayKey, CursorOverlayName)
  defer: cursorOv.destroy()

  # Allocate two ping-pong OpenGL textures for tear-free, flicker-free panel updates,
  # plus static textures for the laser beam and reticle cursor.
  var
    panelTextures: array[2, GLuint]
    laserTex: GLuint
    cursorTex: GLuint
  let
    laserIdleImg = buildLaserTexture(active = false)
    cursorImg = buildCursorTexture()
  panelTextures[0] = createGlTexture(CanvasWidth.int32, CanvasHeight.int32, nil)
  panelTextures[1] = createGlTexture(CanvasWidth.int32, CanvasHeight.int32, nil)
  laserTex = createGlTexture(LaserTexWidth.int32, LaserTexHeight.int32, addr laserIdleImg.data[0])
  cursorTex = createGlTexture(CursorTexSize.int32, CursorTexSize.int32, addr cursorImg.data[0])
  glFlush()
  defer:
    try: ov.clearTexture()
    except CatchableError: discard
    try: laserOv.clearTexture()
    except CatchableError: discard
    try: cursorOv.clearTexture()
    except CatchableError: discard
    glDeleteTextures(2, addr panelTextures[0])
    glDeleteTextures(1, addr laserTex)
    glDeleteTextures(1, addr cursorTex)

  # Top-down Pixie buffers load row 0 at OpenGL v=0; flip vMin=1, vMax=0 for upright OpenGL overlays.
  ov.setWidthMeters(WristPanelWidthM)
  ov.setTexelAspect(1.0'f32)
  ov.setCurvature(CurvatureWrist)
  ov.setSortOrder(0'u32)
  ov.setTextureColorSpace(OvrColorSpaceGamma)
  ov.setTextureBounds(0.0'f32, 1.0'f32, 1.0'f32, 0.0'f32)
  ov.setFlag(OvrFlagVisibleInDashboard, true)
  ov.setFlag(OvrFlagIsPremultiplied, true)
  ov.setFlag(OvrFlagNoBackside, true)
  ov.setAlpha(0.0'f32)
  ov.hide()

  laserOv.setTexelAspect(1.0'f32)
  laserOv.setSortOrder(1'u32)
  laserOv.setTextureColorSpace(OvrColorSpaceGamma)
  laserOv.setTextureBounds(0.0'f32, 1.0'f32, 1.0'f32, 0.0'f32)
  laserOv.setFlag(OvrFlagVisibleInDashboard, true)
  laserOv.setFlag(OvrFlagIsPremultiplied, true)
  laserOv.setTextureGl(laserTex.uint32, OvrColorSpaceGamma)
  laserOv.setAlpha(0.82'f32)
  laserOv.hide()

  cursorOv.setTexelAspect(1.0'f32)
  cursorOv.setSortOrder(2'u32)
  cursorOv.setWidthMeters(CursorWidthIdleM)
  cursorOv.setTextureColorSpace(OvrColorSpaceGamma)
  cursorOv.setTextureBounds(0.0'f32, 1.0'f32, 1.0'f32, 0.0'f32)
  cursorOv.setFlag(OvrFlagVisibleInDashboard, true)
  cursorOv.setFlag(OvrFlagIsPremultiplied, true)
  cursorOv.setTextureGl(cursorTex.uint32, OvrColorSpaceGamma)
  cursorOv.setAlpha(0.95'f32)
  cursorOv.hide()

  var
    pinnedPose = makePinnedPanelPose(vec3(0.0'f32, 1.35'f32, -0.75'f32), VrDevicePose())
    attachedDevice = OvrInvalidDeviceIndex
    attachedSide = ui.side
    attachedPinned = false
    lastAlpha = -1.0'f32
    overlayShown = false
    laserShown = false
    cursorShown = false
    lastTriggerVisual = false
    uploadedOnce = false
    uploadDirty = true
    nextPanelSlot = 0
    lastUploadMs = 0'i64
    loggedUploadError = false
    loggedFirstHit = false
    lastProcessCheckMs = monotonicMs()
    lastGcMs = monotonicMs()
    cachedStateSeq = -1'i64
    cachedState = readState()
    lastPanelPose = pinnedPose
    hasPanelPose = false

  stderr.writeLine("Knobby VR: attached to SteamVR (" & wristSideLabel(ui.side) & ", OpenGL texture mode).")

  while not interrupted.load():
    let now = monotonicMs()
    if now - lastProcessCheckMs >= SteamVrWaitPollMs:
      lastProcessCheckMs = now
      if not isSteamVrRunning():
        stderr.writeLine("Knobby VR: SteamVR exited; detaching overlay.")
        break

    if now - lastGcMs >= 30_000'i64:
      lastGcMs = now
      GC_fullCollect()

    let tracked = ctx.pollTrackedSnapshot(OvrOriginStanding)
    let
      mountIndex = if ui.side.usesRightMount(): tracked.rightIndex else: tracked.leftIndex
      mountPose = if ui.side.usesRightMount(): tracked.rightPose else: tracked.leftPose
      widthM = if ui.pinned: PinnedPanelWidthM else: WristPanelWidthM

    var
      panelPose: PanelPose
      panelValid = false

    if ui.pinned:
      panelPose = pinnedPose
      panelValid = true
      if not attachedPinned:
        ov.setWidthMeters(PinnedPanelWidthM)
        ov.setCurvature(CurvaturePinned)
        ov.setTransformAbsolute(pinnedPose.matrix, OvrOriginStanding)
        attachedPinned = true
        attachedDevice = OvrInvalidDeviceIndex
    elif mountIndex != OvrInvalidDeviceIndex and mountPose.valid:
      panelPose = wristWorldPanelPose(mountPose, ui.side)
      panelValid = true
      if attachedPinned or attachedDevice != mountIndex or attachedSide != ui.side:
        ov.setWidthMeters(WristPanelWidthM)
        ov.setCurvature(CurvatureWrist)
        ov.setTransformTrackedDevice(mountIndex, wristLocalTransform(ui.side))
        attachedPinned = false
        attachedDevice = mountIndex
        attachedSide = ui.side

    if panelValid:
      lastPanelPose = panelPose
      hasPanelPose = true

    let
      forceVisible = ui.draggingFader >= 0
      alpha =
        if panelValid: computeWristFadeAlpha(panelPose, tracked.hmd, ui.pinned, forceVisible)
        else: 0.0'f32
      shouldShow = panelValid and alpha >= VisibleAlphaThreshold

    if shouldShow:
      let (hit, ptrInput, rayOrigin, rayDir, hasRay) = selectPointerRay(tracked, panelPose,
        ui.side, ui.pinned, widthM, allowMargin = ui.draggingFader >= 0)
      let
        trigDown = triggerState(ptrInput, ui.triggerHeld)
        ev = ui.updatePointer(hit, trigDown, now)
      if hit.inBounds and not loggedFirstHit:
        loggedFirstHit = true
        stderr.writeLine("Knobby VR: pointer ray active on panel.")
      case ev.kind
      of veDeckKey:
        stderr.writeLine("Knobby VR: Deck key " & $ev.index)
        enqueueVrAction(VrAction(kind: vaDeckKey, index: ev.index))
      of veMixerButton:
        stderr.writeLine("Knobby VR: Mixer note " & $ev.index)
        enqueueVrAction(VrAction(kind: vaMixerButton, index: ev.index))
      of veFader:
        enqueueVrAction(VrAction(kind: vaFader, index: ev.index, value: ev.value))
      of veSideCycle:
        stderr.writeLine("Knobby VR: switched wrist side to " & wristSideLabel(ui.side))
        saveSide(ui.side)
      of vePinToggle:
        stderr.writeLine("Knobby VR: " & (if ui.pinned: "pinned in space" else: "returned to wrist"))
        if ui.pinned:
          let anchor =
            if hasPanelPose: lastPanelPose.center
            elif tracked.hmd.valid: tracked.hmd.pos + normalize(tracked.hmd.forward) * 0.72'f32
            else: vec3(0.0'f32, 1.35'f32, -0.75'f32)
          pinnedPose = makePinnedPanelPose(anchor, tracked.hmd)
          attachedPinned = false
      of veNone:
        discard

      # Show a 3D laser beam whenever the pointer hand aims toward or hits the panel.
      var showLaser = false
      var laserEnd = rayOrigin + rayDir * LaserGuideLengthM
      if hasRay:
        if hit.hit:
          showLaser = true
          laserEnd = rayOrigin + rayDir * hit.distance
        else:
          let toPanel = panelPose.center - rayOrigin
          if toPanel.length > 0.05'f32 and toPanel.length < 1.8'f32:
            if dot(rayDir, normalize(toPanel)) >= LaserGuideConeDot:
              showLaser = true
              laserEnd = rayOrigin + rayDir * min(toPanel.length, LaserGuideLengthM)

      if showLaser:
        let
          hmdPos = if tracked.hmd.valid: tracked.hmd.pos else: vec3(0.0'f32, 1.6'f32, 0.0'f32)
          (laserMat, laserW) = makeLaserBeamTransform(rayOrigin, laserEnd, hmdPos)
        if trigDown != lastTriggerVisual:
          laserOv.setAlpha(if trigDown: 1.0'f32 else: 0.78'f32)
          cursorOv.setWidthMeters(if trigDown: CursorWidthActiveM else: CursorWidthIdleM)
          lastTriggerVisual = trigDown
        laserOv.setWidthMeters(laserW)
        laserOv.setTransformAbsolute(laserMat, OvrOriginStanding)
        if not laserShown:
          laserOv.show()
          laserShown = true
      elif laserShown:
        laserOv.hide()
        laserShown = false

      if hasRay and hit.inBounds:
        let hitPos = rayOrigin + rayDir * hit.distance
        cursorOv.setTransformAbsolute(makeCursorTransform(hitPos, panelPose), OvrOriginStanding)
        if not cursorShown:
          cursorOv.show()
          cursorShown = true
      elif cursorShown:
        cursorOv.hide()
        cursorShown = false

      let currentSeq = stateGeneration()
      if currentSeq != cachedStateSeq:
        cachedState = readState()
        cachedStateSeq = currentSeq
      if ui.renderFrame(cachedState, now, force = not uploadedOnce, drawInlineCursor = false):
        uploadDirty = true
      if uploadDirty and (not uploadedOnce or now - lastUploadMs >= PanelUploadMinIntervalMs):
        try:
          let tex = panelTextures[nextPanelSlot]
          updateGlTexture(tex, CanvasWidth.int32, CanvasHeight.int32, addr ui.canvas.data[0])
          ov.setTextureGl(tex.uint32, OvrColorSpaceGamma)
          nextPanelSlot = 1 - nextPanelSlot
          uploadedOnce = true
          uploadDirty = false
          lastUploadMs = now
          loggedUploadError = false
        except VrOverlayError as err:
          lastUploadMs = now
          if not loggedUploadError:
            stderr.writeLine("Knobby VR: transient panel upload skipped (" & err.msg & ")")
            loggedUploadError = true
      if abs(alpha - lastAlpha) > 0.015'f32:
        ov.setAlpha(alpha)
        lastAlpha = alpha
      if uploadedOnce and not overlayShown:
        ov.show()
        overlayShown = true
      ctx.waitFrameSync(FrameWaitTimeoutMs)
    else:
      if ui.draggingFader >= 0:
        ui.draggingFader = -1
      ui.cursorValid = false
      ui.triggerHeld = false
      if cursorShown:
        cursorOv.hide()
        cursorShown = false
      if laserShown:
        laserOv.hide()
        laserShown = false
      if overlayShown:
        ov.hide()
        overlayShown = false
        lastAlpha = -1.0'f32
      sleepInterruptible(HiddenSleepMs)

  if once:
    interrupted.store(true)

proc runSmoke(path: string, side: WristSide, useLive = false) =
  ## Render a VR overlay preview frame to PNG without SteamVR or X11.
  let ui = newVrUi(side)
  var state = previewState()
  if useLive:
    let peer = connectLocal(daemonSocketPath())
    defer: peer.close()
    peer.queueMessage(%*{"version": ProtocolVersion, "type": "subscribe"})
    let deadline = monotonicMs() + 3000
    var received = false
    while monotonicMs() < deadline and not received:
      for message in peer.pump():
        if message{"type"}.getStr() == "state":
          state = viewerState(decodeSnapshot($message["state"]))
          state.buttons = message["state"]{"buttonConfig"}
          state.obs = message["state"]{"obs"}
          state.controls = message["state"]{"controls"}
          received = true
          break
      sleep(10)
    if not received:
      raise newException(IOError, "Timed out waiting for live Knobby daemon state.")
  let hit = RayHit(hit: true, inBounds: true, distance: 0.45'f32, u: 0.28'f32, v: 0.56'f32)
  discard ui.updatePointer(hit, triggerDown = false, timeMs = 1000'i64)
  discard ui.renderFrame(state, timeMs = 1000'i64, force = true, drawInlineCursor = true)
  createDir(path.parentDir())
  ui.canvas.writeFile(path)
  echo "Wrote VR smoke render to " & path

proc main() =
  ## Run the Knobby SteamVR wrist overlay daemon or headless PNG smoke renderer.
  var
    smokePath = ""
    smokeLive = false
    once = false
    sideOverride = ""
    index = 1
  while index <= paramCount():
    let arg = paramStr(index)
    case arg
    of "--smoke":
      if index + 1 > paramCount():
        raise newException(ValueError, "--smoke requires an output PNG path.")
      inc index
      smokePath = paramStr(index)
    of "--live":
      smokeLive = true
    of "--once":
      once = true
    of "--side":
      if index + 1 > paramCount():
        raise newException(ValueError, "--side requires outer|inner|top|bottom|right.")
      inc index
      sideOverride = paramStr(index)
    of "--help", "-h":
      echo "Usage: knobby-vr [--once] [--side outer|inner|top|bottom|right] [--smoke PATH [--live]]"
      return
    else:
      raise newException(ValueError, "Unknown argument: " & arg)
    inc index

  let initialSide =
    if sideOverride.len > 0: parseWristSide(sideOverride)
    else: loadSavedSide()

  if smokePath.len > 0:
    runSmoke(smokePath, initialSide, smokeLive)
    return

  var action: Sigaction
  action.sa_handler = proc (sig: cint) {.noconv.} = requestStop()
  discard sigemptyset(action.sa_mask)
  discard sigaction(SIGINT, action, nil)
  discard sigaction(SIGTERM, action, nil)

  startObservers()
  startActionWorker()
  defer:
    stopActionWorker()
    stopObservers()

  let ui = newVrUi(initialSide)
  var
    steamVrSeenSince = 0'i64
    lastError = ""

  while not interrupted.load():
    if not isSteamVrRunning():
      steamVrSeenSince = 0
      lastError = ""
      if once:
        stderr.writeLine("Knobby VR: SteamVR is not running.")
        break
      sleepInterruptible(SteamVrWaitPollMs)
      continue

    let now = monotonicMs()
    if steamVrSeenSince == 0:
      steamVrSeenSince = now
      if not once:
        sleepInterruptible(SteamVrAttachDelayMs)
        continue

    try:
      runSteamVrSession(ui, once)
      lastError = ""
    except VrOverlayError as error:
      if error.msg != lastError:
        stderr.writeLine("Knobby VR: waiting for SteamVR (" & error.msg & ")")
        lastError = error.msg
      if once:
        break
      sleepInterruptible(SteamVrRetryMs)
    except CatchableError as error:
      stderr.writeLine("Knobby VR session error: " & error.msg)
      if once:
        break
      sleepInterruptible(SteamVrRetryMs)

when isMainModule:
  main()
