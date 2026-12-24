# FFXIV Stream Deck Rules & Layout

Conservative rules for Knobby's FFXIV integration (`src/knobby/ffxiv_menu.nim`, `src/knobby/uinput_keys.nim`):

## Rules

1. **1 button press → 1 in-game command:** Each Stream Deck / MIDI press targeting FFXIV may emit at most one single hotkey chord (e.g., `Ctrl+Alt+Shift+1`). Do not chain multi-keystroke timed sequences into FFXIV.
2. **No chat commands:** Never type `/...` strings into chat from Knobby (violates Rule 1 and corrupts in-progress chat input).
3. **Active-window guard:** In-game hotkeys must specify `"window": "ffxiv_dx11.exe"` so they only emit while FFXIV is focused.
4. **Base-game features only:** Native keybinds, shown/hidden hotbars, in-game macros, and `/hotbar copy` role submenus are fair game. To drive `/hotbar copy` submenus cleanly under Rule 1, pair the role-copy keypress with opening the role submenu on the Stream Deck (1 press → 1 role-copy chord + open Deck page), then bind each job button to 1 single slot chord.

## Chord Safety (Linux / Wine)

- Use `Ctrl+Alt+Shift` with top-row digits (`1`–`0`) and letters (`A`–`Z`).
- Do **not** use `F13`–`F24` (XKB remaps them to `XF86*` keys; FFXIV lacks `F17`/`F18`), `Shift+Numpad` (NumLock inversion), or `Ctrl+Alt+F1..F12` (Linux VT switching).
- Note: Knobby's `ffxiv_menu.nim` currently has a pending migration for job buttons from 2-step sequences to the 1-to-1 submenu-tap pattern.
