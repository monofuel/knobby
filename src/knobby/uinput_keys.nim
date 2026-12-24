## Pure-Nim Linux /dev/uinput virtual keyboard for guarded hotkey sequences.

import
  std/[locks, os, osproc, posix, strutils, tables]

type
  KeyChord* = object
    modifiers*: seq[uint16]
    key*: uint16
  InputId {.importc: "struct input_id", header: "<linux/input.h>", bycopy.} = object
    bustype: uint16
    vendor: uint16
    product: uint16
    version: uint16
  UinputSetup {.importc: "struct uinput_setup", header: "<linux/uinput.h>", bycopy.} = object
    id: InputId
    name: array[80, char]
    ff_effects_max: uint32
  InputEvent {.importc: "struct input_event", header: "<linux/input.h>", bycopy.} = object
    time: Timeval
    `type`: uint16
    code: uint16
    value: int32

const
  UinputPath = "/dev/uinput"
  VirtualDeviceName = "Knobby Virtual Hotkeys"
  VirtualVendorId = 0x1209'u16
  VirtualProductId = 0x4b4e'u16
  VirtualVersion = 1'u16
  BusUsb = 0x03'u16
  EvSyn = 0x00'u16
  EvKey = 0x01'u16
  SynReport = 0x00'u16
  UinputSetupWaitMs = 150
  ModifierSettleMs = 15
  KeyHoldMs = 25
  DefaultSequenceDelayMs* = 100
  MaxHotkeySteps* = 8
  MaxHotkeyDelayMs* = 2000
  MaxWindowFilterBytes* = 128

  KeyLeftCtrl = 29'u16
  KeyLeftShift = 42'u16
  KeyLeftAlt = 56'u16
  KeyLeftMeta = 125'u16

  ModifierCodes = {
    "ctrl": KeyLeftCtrl,
    "control": KeyLeftCtrl,
    "shift": KeyLeftShift,
    "alt": KeyLeftAlt,
    "super": KeyLeftMeta,
    "meta": KeyLeftMeta
  }.toTable

  NamedKeyCodes = {
    "esc": 1'u16, "escape": 1'u16,
    "1": 2'u16, "2": 3'u16, "3": 4'u16, "4": 5'u16, "5": 6'u16,
    "6": 7'u16, "7": 8'u16, "8": 9'u16, "9": 10'u16, "0": 11'u16,
    "-": 12'u16, "minus": 12'u16, "=": 13'u16, "equal": 13'u16,
    "backspace": 14'u16, "tab": 15'u16,
    "q": 16'u16, "w": 17'u16, "e": 18'u16, "r": 19'u16, "t": 20'u16,
    "y": 21'u16, "u": 22'u16, "i": 23'u16, "o": 24'u16, "p": 25'u16,
    "[": 26'u16, "]": 27'u16, "enter": 28'u16, "return": 28'u16,
    "a": 30'u16, "s": 31'u16, "d": 32'u16, "f": 33'u16, "g": 34'u16,
    "h": 35'u16, "j": 36'u16, "k": 37'u16, "l": 38'u16,
    ";": 39'u16, "'": 40'u16, "`": 41'u16, "\\": 43'u16,
    "z": 44'u16, "x": 45'u16, "c": 46'u16, "v": 47'u16, "b": 48'u16,
    "n": 49'u16, "m": 50'u16, ",": 51'u16, ".": 52'u16, "/": 53'u16,
    "space": 57'u16,
    "f1": 59'u16, "f2": 60'u16, "f3": 61'u16, "f4": 62'u16,
    "f5": 63'u16, "f6": 64'u16, "f7": 65'u16, "f8": 66'u16,
    "f9": 67'u16, "f10": 68'u16, "f11": 87'u16, "f12": 88'u16,
    "num7": 71'u16, "num8": 72'u16, "num9": 73'u16, "numminus": 74'u16,
    "num4": 75'u16, "num5": 76'u16, "num6": 77'u16, "numplus": 78'u16,
    "num1": 79'u16, "num2": 80'u16, "num3": 81'u16, "num0": 82'u16, "numdot": 83'u16,
    "home": 102'u16, "up": 103'u16, "pageup": 104'u16,
    "left": 105'u16, "right": 106'u16,
    "end": 107'u16, "down": 108'u16, "pagedown": 109'u16,
    "insert": 110'u16, "delete": 111'u16
  }.toTable

var
  UiSetEvbit {.importc: "UI_SET_EVBIT", header: "<linux/uinput.h>".}: culong
  UiSetKeybit {.importc: "UI_SET_KEYBIT", header: "<linux/uinput.h>".}: culong
  UiDevSetup {.importc: "UI_DEV_SETUP", header: "<linux/uinput.h>".}: culong
  UiDevCreate {.importc: "UI_DEV_CREATE", header: "<linux/uinput.h>".}: culong
  UiDevDestroy {.importc: "UI_DEV_DESTROY", header: "<linux/uinput.h>".}: culong
  uinputLock: Lock
  uinputFd {.guard: uinputLock.}: cint = -1

initLock(uinputLock)

proc cIoctl(fd: cint, request: culong): cint {.importc: "ioctl", header: "<sys/ioctl.h>", varargs.}
  ## Call Linux ioctl on an open file descriptor.

proc parseChord*(text: string): KeyChord =
  ## Parse a chord string such as "Ctrl+Alt+Shift+1" into Linux EV_KEY codes.
  let cleaned = text.strip()
  if cleaned.len == 0:
    raise newException(ValueError, "Hotkey chord must not be empty.")
  let parts = cleaned.split('+')
  for index, rawPart in parts:
    let token = rawPart.strip().toLowerAscii()
    if token.len == 0:
      raise newException(ValueError, "Hotkey chord has an empty token: " & text)
    if index < parts.high:
      if not ModifierCodes.hasKey(token):
        raise newException(ValueError, "Unknown hotkey modifier '" & rawPart.strip() & "' in " & text)
      let code = ModifierCodes[token]
      if code notin result.modifiers:
        result.modifiers.add(code)
    else:
      if not NamedKeyCodes.hasKey(token):
        raise newException(ValueError, "Unknown hotkey key '" & rawPart.strip() & "' in " & text)
      result.key = NamedKeyCodes[token]

proc validateChord*(text: string) =
  ## Raise ValueError when a hotkey chord string is invalid or unsupported.
  discard parseChord(text)

proc parseActiveWindowId*(xpropRoot: string): string =
  ## Extract the focused X11 window hex ID from `xprop -root _NET_ACTIVE_WINDOW` output.
  let marker = "#"
  let pos = xpropRoot.find(marker)
  if pos < 0:
    return ""
  let candidate = xpropRoot[pos + 1 .. ^1].strip().splitWhitespace()
  if candidate.len == 0:
    return ""
  let id = candidate[0].strip(chars = {',', ' ', '\t', '\r', '\n'})
  if id.startsWith("0x") and id != "0x0":
    result = id

proc windowMatchesClass*(xpropWindow, targetClass: string): bool =
  ## Report whether `xprop -id <id> WM_CLASS` output matches the requested window class substring.
  if targetClass.strip().len == 0:
    return true
  targetClass.strip().toLowerAscii() in xpropWindow.toLowerAscii()

proc activeWindowMatches*(targetClass: string): bool =
  ## Query X11 for the focused window and check whether its WM_CLASS matches targetClass.
  if targetClass.strip().len == 0:
    return true
  let (rootOut, rootCode) = execCmdEx("xprop -root _NET_ACTIVE_WINDOW 2>/dev/null")
  if rootCode != 0:
    return false
  let winId = parseActiveWindowId(rootOut)
  if winId.len == 0:
    return false
  let (winOut, winCode) = execCmdEx("xprop -id " & quoteShell(winId) & " WM_CLASS 2>/dev/null")
  winCode == 0 and windowMatchesClass(winOut, targetClass)

proc emitEvent(fd: cint, evType, code: uint16, value: int32) =
  ## Write a single Linux input_event record to the virtual keyboard descriptor.
  var ev: InputEvent
  ev.`type` = evType
  ev.code = code
  ev.value = value
  let written = posix.write(fd, addr ev, sizeof(ev))
  if written != sizeof(ev):
    raiseOSError(osLastError(), UinputPath)

proc emitSyn(fd: cint) =
  ## Flush queued input events with a SYN_REPORT packet.
  emitEvent(fd, EvSyn, SynReport, 0)

proc allRegisteredKeyCodes(): seq[uint16] =
  ## Collect every unique Linux keycode the virtual keyboard needs to expose.
  for code in ModifierCodes.values:
    if code notin result:
      result.add(code)
  for code in NamedKeyCodes.values:
    if code notin result:
      result.add(code)

proc ensureVirtualKeyboard(slot: var cint): cint =
  ## Lazily open and register one persistent /dev/uinput virtual keyboard device.
  if slot >= 0:
    return slot
  let fd = posix.open(UinputPath, O_WRONLY or O_NONBLOCK)
  if fd < 0:
    raiseOSError(osLastError(), UinputPath)
  try:
    if cIoctl(fd, UiSetEvbit, cint(EvKey)) < 0 or cIoctl(fd, UiSetEvbit, cint(EvSyn)) < 0:
      raiseOSError(osLastError(), "UI_SET_EVBIT")
    for code in allRegisteredKeyCodes():
      if cIoctl(fd, UiSetKeybit, cint(code)) < 0:
        raiseOSError(osLastError(), "UI_SET_KEYBIT")
    var setup: UinputSetup
    setup.id = InputId(
      bustype: BusUsb,
      vendor: VirtualVendorId,
      product: VirtualProductId,
      version: VirtualVersion
    )
    let copyLen = min(VirtualDeviceName.len, setup.name.len - 1)
    for i in 0..<copyLen:
      setup.name[i] = VirtualDeviceName[i]
    if cIoctl(fd, UiDevSetup, addr setup) < 0:
      raiseOSError(osLastError(), "UI_DEV_SETUP")
    if cIoctl(fd, UiDevCreate) < 0:
      raiseOSError(osLastError(), "UI_DEV_CREATE")
    sleep(UinputSetupWaitMs)
    slot = fd
    result = fd
  except CatchableError:
    discard posix.close(fd)
    raise

proc closeVirtualKeyboard*() =
  ## Destroy and close the virtual keyboard descriptor during daemon shutdown.
  withLock uinputLock:
    if uinputFd >= 0:
      discard cIoctl(uinputFd, UiDevDestroy)
      discard posix.close(uinputFd)
      uinputFd = -1

proc sendChord(fd: cint, chord: KeyChord) =
  ## Emit a single modifier+key press and release with clean settle intervals.
  for modifier in chord.modifiers:
    emitEvent(fd, EvKey, modifier, 1)
  if chord.modifiers.len > 0:
    emitSyn(fd)
    sleep(ModifierSettleMs)
  emitEvent(fd, EvKey, chord.key, 1)
  emitSyn(fd)
  sleep(KeyHoldMs)
  emitEvent(fd, EvKey, chord.key, 0)
  emitSyn(fd)
  if chord.modifiers.len > 0:
    sleep(ModifierSettleMs)
    for index in countdown(chord.modifiers.high, 0):
      emitEvent(fd, EvKey, chord.modifiers[index], 0)
    emitSyn(fd)

proc sendKeySequence*(chords: seq[string], delayMs = DefaultSequenceDelayMs, windowClass = "") =
  ## Parse and emit one or more hotkey chords via /dev/uinput, optionally guarded by focused WM_CLASS.
  if chords.len == 0:
    return
  var parsed: seq[KeyChord]
  for text in chords:
    parsed.add(parseChord(text))
  if windowClass.len > 0 and not activeWindowMatches(windowClass):
    echo "Hotkey skipped: active window does not match " & windowClass
    return
  let gap = if delayMs > 0: delayMs else: DefaultSequenceDelayMs
  withLock uinputLock:
    let fd = ensureVirtualKeyboard(uinputFd)
    for index, chord in parsed:
      sendChord(fd, chord)
      if index < parsed.high:
        sleep(gap)
