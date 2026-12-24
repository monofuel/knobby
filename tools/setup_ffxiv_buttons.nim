## Apply the FFXIV Stream Deck submenu hierarchy to the live Knobby daemon.

import
  std/[json, os, strutils, tables],
  ../src/knobby/[button_client, ffxiv_menu]

const
  DefaultAssetsDirectory = currentSourcePath().parentDir().parentDir() / "assets"

proc main() =
  ## Import FFXIV pixel-art assets and install or upgrade the FFXIV submenu hierarchy live.
  var
    apply = false
    refresh = false
    assetsDirectory = DefaultAssetsDirectory
  for arg in commandLineParams():
    if arg == "--apply":
      apply = true
    elif arg == "--refresh":
      refresh = true
    else:
      assetsDirectory = absolutePath(arg)
  if not apply:
    quit("Usage: setup_ffxiv_buttons --apply [--refresh] [ASSETS_DIRECTORY]", 2)

  let
    homeDir = getHomeDir().strip(leading = false, chars = {'/'})
    current = requireConfigResult(requestConfig("config.get"))["envelope"]["config"]
  var previewArt = initTable[string, string]()
  for name in ffxivArtworkNames():
    previewArt[name] = "assets/" & name.extractFilename() & ".png"
  if not refresh:
    let preview = installFfxivMenu(current, previewArt, homeDir = homeDir, refresh = false)
    if preview == current:
      echo "FFXIV menu is already up to date; existing edits were preserved."
      return

  var artwork = initTable[string, string]()
  for name in ffxivArtworkNames():
    let path = assetsDirectory / (name & ".png")
    if not fileExists(path):
      raise newException(IOError, "Missing FFXIV icon asset: " & path)
    artwork[name] = runConfigOperation("config.importAsset", %*{"source": path})["path"].getStr()

  let envelope = requireConfigResult(requestConfig("config.get"))["envelope"]
  envelope["config"] = installFfxivMenu(envelope["config"], artwork, homeDir = homeDir, refresh = refresh)
  echo runConfigOperation("config.apply", %*{"envelope": envelope})

when isMainModule:
  main()
