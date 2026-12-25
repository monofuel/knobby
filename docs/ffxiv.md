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

## Deck layout

Open **Games → FFXIV**. Home and Menu stay on keys 1 and 5. Key 15 opens the
dashboard on the main page and returns directly to FFXIV from every subpage.

| Page | Keys |
| --- | --- |
| FFXIV | 2 Start FFXIV, 3 Jobs, 4 More, 6 Teleport, 7 Return, 8 Alpaca, 9 Repair, 10 Saddlebag, 11 Camera Mode, 12 Logs, 13 Timers, 14 Emotes, 15 Dashboard |
| Logs | 2 Crafting, 3 Gathering, 4 Challenge, 6 Wondrous Tails, 7 Currency |
| More | 2 HUDs, 4 Dash Tabs, 6 Sprint, 7 Maelstrom Ticket, 8 Change Pose, 9 Quests, 13 Links, 14 Tools |
| More → HUDs | Keys 2, 3, 4 and 6 select layouts 1 through 4 |
| Jobs | 2 Healers, 3 Tanks & Melee, 4 Ranged & Magic, 6 Craft & Gather |

The dashboard service runs independently. The Tools page has Config Dir and Logs Dir.

## Game-side bindings

All suffixes below use Ctrl+Alt+Shift in Keybind 2. The FFXIV hotbar slot alphabet is
`1234567890AB`. The last three slots use `0`, `A` and `B`.

| Suffix | Button | FFXIV command |
| --- | --- | --- |
| 9 | Teleport | `HOTBAR_6_B` |
| 0 | Return | `HOTBAR_6_A` |
| M | Alpaca | `HOTBAR_7_6` |
| N | Repair | `HOTBAR_6_4` |
| O | Saddlebag | `HOTBAR_6_2` |
| P | Crafting Log | `HOTBAR_6_1` |
| Q | Gathering Log | `HOTBAR_6_9` |
| R | Timers | `HOTBAR_9_9` |
| S | Challenge Log | `HOTBAR_9_0` |
| T | Wondrous Tails | `HOTBAR_9_6` |
| U | Emotes | `HOTBAR_6_7` |
| V | CameraMode | `HOTBAR_9_A` |
| W | Sprint | `HOTBAR_10_B` |
| X | Currency | `HOTBAR_6_0` |
| Y | Maelstrom Ticket | `HOTBAR_6_3` |
| Z | Change Pose | `HOTBAR_10_6` |

The existing HUDs use 1–4. The role copy macros use 5–8 in Healer, Craft & Gather,
Tanks & Melee and Ranged & Magic order. A–L select the twelve shared Bar 8 slots.

The FFXIV crafter owns game configuration. Run
`nix develop --command nim r tools/setup_ffxiv_buttons.nim --apply` after verifying
the game bindings with FFXIV closed. The optional `--pending` mode displays the
new utility keys with no action until the next normal apply. Applying a configuration
returns the Deck to Home.

The setup tool imports local PNGs from `~/Documents/Projects/FFXIV/ffxiv_assets/assets/`
for jobs, travel, logs and other utilities. The repository provides original pixel
art for navigation, HUDs, web links, Beastmaster and utilities without matching files.
