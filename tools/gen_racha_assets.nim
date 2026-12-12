## Generate crisp Stream Deck PNG artwork for the Racha Desktop submenu.

import
  std/[os, osproc, strformat, strutils]

proc findBoldFont(): string =
  ## Locate DejaVu Sans Bold via fontconfig for ffmpeg drawtext rendering.
  let (outText, code) = execCmdEx("fc-match -f '%{file}' 'DejaVu Sans:style=Bold'")
  if code == 0 and outText.strip().len > 0:
    return outText.strip()
  quit("Could not locate DejaVu Sans Bold via fc-match.", 1)

proc escText(s: string): string =
  ## Escape special characters for ffmpeg drawtext filter arguments.
  s.replace("\\", "\\\\").replace(":", "\\:").replace("'", "\\'")

proc renderCard(font, outPath, borderHex, bgHex, accentHex, topText, midText, botText: string) =
  ## Render one 288x288 Stream Deck button PNG using ffmpeg.
  createDir(outPath.parentDir())
  let
    t1 = escText(topText)
    t2 = escText(midText)
    t3 = escText(botText)
    vf = @[
      fmt"drawbox=x=0:y=0:w=288:h=288:color={borderHex}:t=12",
      fmt"drawbox=x=18:y=194:w=252:h=4:color={borderHex}@0.8:t=fill",
      fmt"drawtext=fontfile='{font}':text='{t1}':fontcolor={accentHex}:fontsize=36:x=(w-text_w)/2:y=38",
      fmt"drawtext=fontfile='{font}':text='{t2}':fontcolor=white:fontsize=44:x=(w-text_w)/2:y=108",
      fmt"drawtext=fontfile='{font}':text='{t3}':fontcolor={accentHex}:fontsize=32:x=(w-text_w)/2:y=218"
    ].join(",")
  let args = @[
    "-y", "-v", "error",
    "-f", "lavfi", "-i", fmt"color=c={bgHex}:s=288x288:d=1",
    "-vf", vf,
    "-frames:v", "1",
    outPath
  ]
  let p = startProcess("ffmpeg", args = args, options = {poUsePath, poParentStreams})
  if waitForExit(p) != 0:
    quit("ffmpeg failed for " & outPath, 1)
  close(p)

proc main() =
  ## Generate all Racha submenu icon PNGs into assets/racha/.
  let
    font = findBoldFont()
    dir = currentSourcePath().parentDir().parentDir() / "assets" / "racha"
  renderCard(font, dir / "menu.png", "#a855f7", "#140b24", "#e9d5ff", "DESKTOP", "RACHA", "MATE")
  renderCard(font, dir / "back.png", "#64748b", "#0f172a", "#cbd5e1", "", "BACK", "MAIN")
  renderCard(font, dir / "quip.png", "#f43f5e", "#1f0912", "#fda4af", "VOICE", "QUIP", "SASS")
  renderCard(font, dir / "desktop.png", "#475569", "#0b0f17", "#94a3b8", "RACHA", "MATE", "OFF")
  renderCard(font, dir / "desktop-running.png", "#f59e0b", "#1c1304", "#fde68a", "RACHA", "MATE", "WAIT")
  renderCard(font, dir / "desktop-ready.png", "#10b981", "#061b14", "#6ee7b7", "RACHA", "MATE", "ON")
  renderCard(font, dir / "desktop-unavailable.png", "#ef4444", "#1d0707", "#fca5a5", "RACHA", "MATE", "ERR")
  renderCard(font, dir / "garden.png", "#475569", "#0b0f17", "#94a3b8", "SAKURA", "GARDEN", "OFF")
  renderCard(font, dir / "garden-running.png", "#f59e0b", "#1c1304", "#fde68a", "SAKURA", "GARDEN", "WAIT")
  renderCard(font, dir / "garden-ready.png", "#10b981", "#061b14", "#6ee7b7", "SAKURA", "GARDEN", "ON")
  renderCard(font, dir / "garden-unavailable.png", "#ef4444", "#1d0707", "#fca5a5", "SAKURA", "GARDEN", "ERR")
  renderCard(font, dir / "outfit-monk.png", "#818cf8", "#101129", "#c7d2fe", "OUTFIT", "MONK", "05")
  renderCard(font, dir / "outfit-sage.png", "#2dd4bf", "#071c1b", "#99f6e4", "OUTFIT", "SAGE", "02")
  renderCard(font, dir / "outfit-sage-w.png", "#14b8a6", "#061918", "#5eead4", "OUTFIT", "SAGE+W", "01")
  renderCard(font, dir / "outfit-gather.png", "#eab308", "#1c1705", "#fef08a", "OUTFIT", "GATHER", "04")
  renderCard(font, dir / "outfit-small.png", "#ec4899", "#1e0916", "#fbcfe8", "OUTFIT", "SMALL+G", "06")
  renderCard(font, dir / "outfit-next.png", "#38bdf8", "#0b1220", "#bae6fd", "OUTFIT", "NEXT", "CYCLE")
  echo "Generated Racha Stream Deck icons in " & dir

when isMainModule:
  main()
