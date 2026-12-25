import
  std/[json, locks, strutils],
  ./[common, ipc]

type
  CielState* = enum
    unknown, battery, comfyRunning, hippoBusy, lowMemory, stopped, loading, draining, ready,
    failed, noListener
  CielCommand* = proc (command: string, args: seq[string], timeoutMs: int): string {.gcsafe.}
  CielControl* = object
    observed*: CielState
    observedAt*, deadline*, listenerDeadline: int64
    target*: CielState
    queued*: bool

const
  Host = "10.11.2.21"
  Unit = "hippo-leap-cieldalaes.service"
  Power = "/sys/class/power_supply/ACAD/online"
  BatteryStatus = "/sys/class/power_supply/BAT1/status"
  SshArgs = @["-n", "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes",
    "-o", "ConnectTimeout=2", "monofuel@" & Host]
  SshTimeout = 3500
  MinMemAvailableKb* = 33_554_432 # 32 GiB minimum for Qwen4-35B + 262k x 2 KV + 4 GiB prefix cache.
  CheckComfy = "containers=$(docker container ls --format \"{{.Names}}\"); comfy=off; " &
    "for container in $containers; do case \"$container\" in " &
    "racha-comfyui|code_amd-comfyui-1) comfy=running ;; esac; done"
  CheckHippo = "hippo=unknown; pgrep -x hippo_leap >/dev/null 2>&1 && hippo=running" &
    " || { test $? = 1 && hippo=off; }"
  CheckMem = "mem=\"\"; while read k v _; do if test \"$k\" = MemAvailable:; then mem=$v; break; fi; done < /proc/meminfo; test -n \"$mem\""
  # Keep health on loopback inside the same SSH probe. Preserve HTTP 503 drain bodies.
  Inspect = "sh -c 'set -e; cat " & Power & " " & BatteryStatus &
    "; unit=$(systemctl --user show " & Unit & " -p LoadState -p ActiveState)" &
    "; " & CheckComfy & "; " & CheckHippo & "; " & CheckMem &
    "; echo \"$unit\"; echo ComfyState=$comfy; echo HippoProc=$hippo; echo MemAvailableKb=$mem" &
    "; if test \"$comfy\" = off && echo \"$unit\" | grep -qx ActiveState=active; then " &
    "curl -sS --noproxy \"*\" --max-time 1 http://127.0.0.1:1235/health" &
    " || { test $? = 7 && echo refused; }; fi'"
  FreshMs = 10_000
  PendingMs = 60_000
  # A cold model load over Wi-Fi took 791 seconds before the listener opened.
  ColdLoadMs = 20 * 60_000
  PollMs = 5000
  TransitionMs = 1500

var
  lock: Lock
  control {.guard: lock.}: CielControl

initLock(lock)

proc parseMemAvailableKb(line: string): int64 =
  ## Parse a MemAvailableKb probe line, or return -1 when missing or malformed.
  const Prefix = "MemAvailableKb="
  if not line.startsWith(Prefix): return -1
  let raw = line[Prefix.len .. ^1]
  if raw.len == 0 or raw.len > 15: return -1
  for ch in raw:
    if ch notin {'0'..'9'}: return -1
  result = parseBiggestInt(raw)

proc probeCiel*(run: CielCommand = runAudioCommand): CielState =
  ## Require independent power, unit, process, and memory evidence even when health responds.
  let lines = run("ssh", SshArgs & Inspect, SshTimeout).strip().split('\n', maxsplit = 7)
  if lines.len == 0: return unknown
  if lines[0] == "0" or "Discharging" in lines: return battery
  if lines.len < 7 or lines[0] != "1" or "LoadState=loaded" notin lines: return unknown
  if lines[4] == "ComfyState=running": return comfyRunning
  if lines[4] != "ComfyState=off": return unknown
  let
    hippoProc = lines[5]
    memAvailableKb = parseMemAvailableKb(lines[6])
  if hippoProc notin ["HippoProc=off", "HippoProc=running"] or memAvailableKb < 0:
    return unknown
  if "ActiveState=deactivating" in lines: return draining
  if "ActiveState=activating" in lines or "ActiveState=reloading" in lines: return loading
  if "ActiveState=active" in lines:
    if lines.len != 8: return unknown
    if lines[7] == "refused": return noListener
    let health = parseJson(lines[7])
    case health{"state"}.getStr()
    of "ready":
      if health{"status"}.getStr() == "ok" and health{"loaded"}.getBool(): return ready
    of "loading": return loading
    of "draining": return draining
    else: return unknown
  if "ActiveState=inactive" in lines or "ActiveState=failed" in lines:
    if hippoProc == "HippoProc=running": return hippoBusy
    if memAvailableKb < MinMemAvailableKb: return lowMemory
    if "ActiveState=inactive" in lines: return stopped
    return failed
  return unknown

proc changeCiel*(target: CielState, run: CielCommand = runAudioCommand) =
  ## Compare the requested direction again on the host, never reverse a stale press.
  let
    readState = "state=$(systemctl --user show -p ActiveState --value " & Unit & ")"
    checkPower = "ac=$(cat " & Power & "); bat=$(cat " & BatteryStatus &
      "); test \"$ac\" = 1; test \"$bat\" != Discharging"
    operation = if target == ready:
      "test \"$state\" = inactive || test \"$state\" = failed; " &
      checkPower & "; " & CheckComfy & "; test \"$comfy\" = off; " &
      CheckHippo & "; test \"$hippo\" = off; " &
      CheckMem & "; test \"$mem\" -ge " & $MinMemAvailableKb & "; " &
      "if test \"$state\" = failed; then systemctl --user reset-failed " & Unit &
      "; fi; systemctl --user --no-block start " & Unit
    else:
      "test \"$state\" = active; systemctl --user --no-block stop " & Unit
    command = "sh -c 'set -e; " & readState & "; " & operation & "'"
  discard run("ssh", SshArgs & command, SshTimeout)

proc face*(state: CielControl, now: int64): string =
  ## Suppress stale observations and show pending feedback in both directions.
  if state.queued or now < state.deadline: return "running"
  if now - state.observedAt > FreshMs: return "unavailable"
  case state.observed
  of ready: "ready"
  of stopped, failed: "off"
  of loading, draining: "running"
  of noListener: (if now < state.listenerDeadline: "running" else: "unavailable")
  else: "unavailable"

proc press*(state: var CielControl, now: int64) =
  ## Queue only a known, actionable direction with no operation in progress.
  case state.face(now)
  of "ready": state.target = stopped
  of "off": state.target = ready
  else: return
  state.queued = true
  state.deadline = now + PendingMs

proc requestCieldalaes*() =
  ## Leave all network activity on the service worker.
  withLock lock:
    control.press(monotonicMs())

proc cieldalaesStatus*(): JsonNode =
  ## Return a small snapshot for both the Deck and editor.
  withLock lock:
    result = %*{"state": control.face(monotonicMs()), "observation": $control.observed}

proc observe*(state: var CielControl, value: CielState, now: int64) =
  ## End pending feedback on confirmation, loss of authority, or timeout.
  if value == noListener and state.observed != noListener:
    state.listenerDeadline = if state.observed == ready: 0'i64 else: now + ColdLoadMs
  state.observed = value
  state.observedAt = now
  if value == state.target or
      value in {unknown, battery, comfyRunning, hippoBusy, lowMemory, failed, noListener} or
      now >= state.deadline:
    state.deadline = 0

proc pollCieldalaes*(visible: bool, run: CielCommand = runAudioCommand, now = monotonicMs()) =
  ## One worker consumes each press once and polls only visible or pending controls.
  var target = unknown
  withLock lock:
    if control.queued:
      target = control.target
      control.queued = false
    else:
      let
        pending = control.deadline != 0
        interval = if pending or control.observed in {loading, draining}: TransitionMs else: PollMs
      if not visible and not pending: return
      if control.observedAt != 0 and now - control.observedAt < interval: return
  var value = unknown
  try:
    if target != unknown: changeCiel(target, run)
    value = probeCiel(run)
  except OSError, JsonParsingError:
    if target != unknown: echo "Cieldalaes command or readback failed: ", getCurrentExceptionMsg()
  withLock lock:
    if not control.queued: control.observe(value, monotonicMs())
