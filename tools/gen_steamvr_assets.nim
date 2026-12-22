## Generate 72x72 Knobby-styled pixel-art SteamVR toggle icons into assets/games/.

import
  std/[os, tables],
  ./pixel_button

type
  SteamVrStateStyle = object
    suffix: string
    theme: ButtonTheme
    tag: string
    visor: Rgb
    visorHi: Rgb
    dimBody: bool
    slash: bool

const
  HeadsetArt = [
    "....OOOOOOOO....",
    "...OGGGGGGGGO...",
    "..OGGDDDDDDGGO..",
    ".OOOOOOOOOOOOOO.",
    "OOWWWWWWWWWWWWOO",
    "OGWVVVVVVVVVVWGO",
    "OGWVHHHHHHHHVWGO",
    "OGWVVVVVVVVVVWGO",
    "OGWVVVOOOOOVVWGO",
    "OOWWWOGDDGOWWWOO",
    ".OOOOO....OOOOO."
  ]

proc headsetPalette(st: SteamVrStateStyle): Table[char, Rgb] =
  ## Build a theme-coordinated VR headset palette for one SteamVR toggle state.
  {
    'O': OutlineCol,
    'D': if st.dimBody: rgb(0x202226) else: rgb(0x1b1e24),
    'G': if st.dimBody: rgb(0x4c5058) else: rgb(0x6e7684),
    'W': if st.dimBody: rgb(0x787d86) else: rgb(0xd4dde8),
    'V': st.visor,
    'H': st.visorHi
  }.toTable()

proc main() =
  ## Generate the four stateful 72x72 SteamVR button faces into assets/games/.
  let dir = currentSourcePath().parentDir().parentDir() / "assets" / "games"
  createDir(dir)
  const States = [
    SteamVrStateStyle(suffix: "", theme: ThemeSlate, tag: "OFF",
      visor: rgb(0x3b4452), visorHi: rgb(0x5c687a), dimBody: true, slash: false),
    SteamVrStateStyle(suffix: "-running", theme: ThemeAmber, tag: "WAIT",
      visor: rgb(0xf59e0b), visorHi: rgb(0xffe27a), dimBody: false, slash: false),
    SteamVrStateStyle(suffix: "-ready", theme: ThemeGreen, tag: "ON",
      visor: rgb(0x22c55e), visorHi: rgb(0xb8f8c4), dimBody: false, slash: false),
    SteamVrStateStyle(suffix: "-unavailable", theme: ThemeRed, tag: "ERR",
      visor: rgb(0xef4444), visorHi: rgb(0xffa498), dimBody: false, slash: true)
  ]
  for st in States:
    var canvas = newButtonCanvas(st.theme)
    canvas.drawSprite(HeadsetArt, headsetPalette(st), scale = 3, centerY = 24, centerX = 36)
    if st.slash:
      canvas.drawSlash(16, 38, 55, 9, OutlineCol, thickness = 3)
      canvas.drawSlash(17, 37, 56, 10, rgb(0xffffff), thickness = 2)
    canvas.drawLabel(st.theme, "STEAMVR", st.tag)
    canvas.saveButtonPng(dir / ("steamvr" & st.suffix & ".png"))
  echo "Generated 72x72 pixel-art SteamVR Stream Deck icons in " & dir

when isMainModule:
  main()
