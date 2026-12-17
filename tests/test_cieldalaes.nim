import
  std/[json, strutils, unittest],
  knobby/[cieldalaes, controls_state, ipc]

const
  Online = "1\nCharging\nLoadState=loaded\nActiveState="
  Healthy = """{"state":"ready","status":"ok","loaded":true}"""

var
  unit {.threadvar.}: string
  health {.threadvar.}: string
  commands {.threadvar.}: seq[string]

proc fixture(command: string, args: seq[string], timeoutMs: int): string =
  ## Emulate only bounded Cieldalaes probes and capture every attempted mutation.
  doAssert command == "ssh" and "BatchMode=yes" in args and timeoutMs <= 3500
  if "--max-time 1 http://127.0.0.1:1235/health" in args[^1]:
    return if unit.endsWith("=active"): unit & "\n" & health else: unit
  commands.add(args[^1])
  if "start " in args[^1]: raise newException(OSError, "start rejected")
  unit = Online & "deactivating"

suite "Cieldalaes inference":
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
  test "duplicate presses do not retry a failed start or interrupt drain":
    let later = monotonicMs() + 20_000
    unit = Online & "inactive"
    pollCieldalaes(true, fixture)
    requestCieldalaes()
    requestCieldalaes()
    check cieldalaesStatus()["state"].getStr() == "running"
    pollCieldalaes(false, fixture)
    check commands.len == 1
    check "ACAD/online)\" = 1 && systemctl --user --no-block start hippo-leap-cieldalaes.service" in commands[0]
    check cieldalaesStatus()["state"].getStr() == "unavailable"
    unit = Online & "active"
    health = Healthy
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
    pollCieldalaes(false, fixture, later)
    check cieldalaesStatus()["state"].getStr() == "off"
    check commands.len == 2
