import
  std/[json, strutils, unittest],
  knobby/[cieldalaes, controls_state, ipc]

const
  Online = "1\nCharging\nLoadState=loaded\nActiveState="
  Healthy = """{"state":"ready","status":"ok","loaded":true}"""

var
  unit {.threadvar.}: string
  health {.threadvar.}: string
  comfy {.threadvar.}: string
  hippo {.threadvar.}: string
  memKb {.threadvar.}: string
  commands {.threadvar.}: seq[string]

proc fixture(command: string, args: seq[string], timeoutMs: int): string =
  ## Emulate only bounded Cieldalaes probes and capture every attempted mutation.
  doAssert command == "ssh" and "BatchMode=yes" in args and timeoutMs <= 3500
  if "--max-time 1 http://127.0.0.1:1235/health" in args[^1]:
    doAssert "racha-comfyui|code_amd-comfyui-1" in args[^1]
    doAssert "pgrep -x hippo_leap" in args[^1]
    doAssert "/proc/meminfo" in args[^1]
    if comfy == "unreachable": raise newException(OSError, "SSH unavailable")
    let response = unit & "\nComfyState=" & comfy & "\nHippoProc=" & hippo & "\nMemAvailableKb=" & memKb
    return if unit.endsWith("=active"): response & "\n" & health else: response
  commands.add(args[^1])
  if "start " in args[^1]: raise newException(OSError, "start rejected")
  unit = Online & "deactivating"

suite "Cieldalaes inference":
  setup:
    comfy = "off"
    hippo = "off"
    memKb = "40000000"

  test "cold load stays amber across a 791 second startup but expires":
    var state: CielControl
    state.observe(stopped, 1)
    state.press(2)
    state.queued = false
    unit = Online & "active"
    health = "refused"
    state.observe(probeCiel(fixture), 3)
    check state.face(4) == "running"
    state.observe(noListener, 791_000)
    check state.face(791_000) == "running"
    state.observe(noListener, 1_300_000)
    check state.face(1_300_000) == "unavailable"
    state.observe(ready, 1_301_000)
    check state.face(1_320_000) == "unavailable"
    state.observe(noListener, 1_321_000)
    check state.face(1_321_000) == "unavailable"
  test "AC and loaded unit gate health, including cached or misleading ready responses":
    health = Healthy
    unit = "0\nLoadState=loaded\nActiveState=active"
    check probeCiel(fixture) == battery
    unit = Online.replace("Charging", "Discharging") & "active"
    check probeCiel(fixture) == battery
    unit = "1\nCharging\nLoadState=not-found\nActiveState=inactive"
    check probeCiel(fixture) == unknown
    unit = Online & "inactive"
    check probeCiel(fixture) == stopped
    unit = Online & "failed"
    check probeCiel(fixture) == failed
    unit = Online & "active"
    check probeCiel(fixture) == ready
    health = Healthy.replace("true", "false")
    check probeCiel(fixture) == unknown
    health = Healthy.replace("ok", "error")
    check probeCiel(fixture) == unknown
    health = """{"state":"loading"}"""
    check probeCiel(fixture) == loading
    health = """{"state":"draining"}"""
    check probeCiel(fixture) == draining
  test "ComfyUI, unknown Docker state, and failed SSH observations cannot queue a start":
    var state: CielControl
    unit = Online & "failed"
    state.observe(probeCiel(fixture), 1)
    check state.face(1) == "off"
    state.press(2)
    check state.queued
    check state.target == ready
    state = CielControl()
    comfy = "running"
    state.observe(probeCiel(fixture), 3)
    check state.observed == comfyRunning
    state.press(4)
    check not state.queued
    comfy = "unknown"
    check probeCiel(fixture) == unknown
    comfy = "unreachable"
    pollCieldalaes(true, fixture, monotonicMs() + 20_000)
    requestCieldalaes()
    check cieldalaesStatus()["state"].getStr() == "unavailable"
    check commands.len == 0
  test "duplicate presses do not retry a failed start or interrupt drain":
    let later = monotonicMs() + 20_000
    unit = Online & "failed"
    pollCieldalaes(true, fixture, later)
    requestCieldalaes()
    requestCieldalaes()
    check cieldalaesStatus()["state"].getStr() == "running"
    pollCieldalaes(false, fixture)
    check commands.len == 1
    let
      power = commands[0].find("test \"$ac\" = 1")
      containers = commands[0].find("racha-comfyui|code_amd-comfyui-1")
      guard = commands[0].find("test \"$comfy\" = off")
      hippoCheck = commands[0].find("pgrep -x hippo_leap")
      hippoGuard = commands[0].find("test \"$hippo\" = off")
      memCheck = commands[0].find("/proc/meminfo")
      memGuard = commands[0].find("test \"$mem\" -ge " & $MinMemAvailableKb)
      reset = commands[0].find("systemctl --user reset-failed")
      start = commands[0].find("systemctl --user --no-block start")
    check 0 < power and power < containers and containers < guard and
      guard < hippoCheck and hippoCheck < hippoGuard and
      hippoGuard < memCheck and memCheck < memGuard and
      memGuard < reset and reset < start
    check cieldalaesStatus()["state"].getStr() == "unavailable"
    unit = Online & "active"
    health = Healthy
    hippo = "running"
    memKb = "24000000"
    pollCieldalaes(true, fixture, later)
    check controlVisualState("hippoCieldalaes", readControlStatus()) == "ready"
    requestCieldalaes()
    check cieldalaesStatus()["state"].getStr() == "running"
    pollCieldalaes(false, fixture)
    requestCieldalaes()
    check commands.len == 2
    check commands[1].endsWith("--no-block stop hippo-leap-cieldalaes.service'")
    check cieldalaesStatus()["state"].getStr() == "running"
    unit = Online & "inactive"
    hippo = "off"
    memKb = "40000000"
    pollCieldalaes(false, fixture, later)
    check cieldalaesStatus()["state"].getStr() == "off"
    check commands.len == 2
  test "other hippo_leap process and low RAM block starting but never block active service":
    var state: CielControl
    unit = Online & "inactive"
    hippo = "running"
    memKb = "26218484"
    state.observe(probeCiel(fixture), 1)
    check state.observed == hippoBusy
    check state.face(1) == "unavailable"
    state.press(2)
    check not state.queued
    check controlStatusDescription("hippoCieldalaes",
      %*{"hippoCieldalaes": {"state": "unavailable", "observation": "hippoBusy"}}) ==
      "Cieldalaes busy: another hippo_leap process is running."
    unit = Online & "failed"
    check probeCiel(fixture) == hippoBusy

    hippo = "off"
    memKb = $(MinMemAvailableKb - 1)
    state.observe(probeCiel(fixture), 3)
    check state.observed == lowMemory
    check state.face(3) == "unavailable"
    state.press(4)
    check not state.queued
    check controlStatusDescription("hippoCieldalaes",
      %*{"hippoCieldalaes": {"state": "unavailable", "observation": "lowMemory"}}) ==
      "Cieldalaes blocked: less than 32 GiB RAM available."

    memKb = $MinMemAvailableKb
    check probeCiel(fixture) == failed
    unit = Online & "inactive"
    check probeCiel(fixture) == stopped

    hippo = "bogus"
    check probeCiel(fixture) == unknown
    hippo = "off"
    memKb = "notanumber"
    check probeCiel(fixture) == unknown

    # When hippo-leap-cieldalaes.service itself is active or transitioning, its own
    # hippo_leap process and RAM footprint must not mark it busy or block stopping.
    hippo = "running"
    memKb = "20000000"
    health = Healthy
    unit = Online & "active"
    check probeCiel(fixture) == ready
    unit = Online & "activating"
    check probeCiel(fixture) == loading
    unit = Online & "deactivating"
    check probeCiel(fixture) == draining
