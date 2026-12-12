import
  std/[os, osproc, strformat, strutils]

proc findBoldFont(): string =
  let (outText, code) = execCmdEx("fc-match -f '%{file}' 'DejaVu Sans:style=Bold'")
  if code == 0 and outText.strip().len > 0:
    return outText.strip()
  quit("Could not locate DejaVu Sans Bold via fc-match.", 1)

proc escText(s: string): string =
  s.replace("\\", "\\\\").replace(":", "\\:").replace("'", "\\'")

proc renderCard(font, outPath, borderHex, bgHex, accentHex, topText, midText, botText: string) =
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
  let
    font = findBoldFont()
    dir = currentSourcePath().parentDir().parentDir() / "assets" / "monolab"
  renderCard(font, dir / "menu.png", "#38bdf8", "#0b1220", "#7dd3fc", "COMFYUI", "MONOLAB", "LAB")
  renderCard(font, dir / "back.png", "#64748b", "#0f172a", "#cbd5e1", "", "BACK", "MAIN")
  const targets = [
    (file: "racha-hs", top: "RACHA", mid: "HIGH-STL", port: ":8188"),
    (file: "racha-azem", top: "RACHA", mid: "AZEM", port: ":8188"),
    (file: "monofuel-hs", top: "MONO", mid: "HIGH-STL", port: ":8189"),
    (file: "monofuel-azem", top: "MONO", mid: "AZEM", port: ":8189"),
  ]
  const states = [
    (suffix: "", border: "#475569", bg: "#0b0f17", accent: "#94a3b8", tag: "OFF"),
    (suffix: "-running", border: "#f59e0b", bg: "#1c1304", accent: "#fde68a", tag: "WAIT"),
    (suffix: "-ready", border: "#10b981", bg: "#061b14", accent: "#6ee7b7", tag: "ON"),
    (suffix: "-unavailable", border: "#ef4444", bg: "#1d0707", accent: "#fca5a5", tag: "BLOCK"),
  ]
  for t in targets:
    for st in states:
      let bot = if st.suffix == "": t.port & " " & st.tag else: t.port & " " & st.tag
      renderCard(font, dir / (t.file & st.suffix & ".png"),
        st.border, st.bg, st.accent, t.top, t.mid, bot)
  echo "Generated Monolab Stream Deck icons in " & dir

when isMainModule:
  main()
