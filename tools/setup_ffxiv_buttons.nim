## Apply the FFXIV Stream Deck submenu hierarchy to the live Knobby daemon.

import
  std/[json, os, strutils, tables],
  ../src/knobby/[button_client, ffxiv_menu]

const
  DefaultAssetsDirectory = currentSourcePath().parentDir().parentDir() / "assets"
  UtilityIcons = [
    ("teleport", "teleport"), ("return", "return"), ("repair", "repair"),
    ("alpaca", "alpaca"), ("saddlebag", "chocobo_saddlebag"), ("timers", "timers"),
    ("emotes", "emotes"), ("crafting-log", "crafting_log"), ("gathering-log", "gathering_log"),
    ("challenge-log", "challenge_log"), ("currency", "currency"), ("sprint", "sprint")
  ]

proc artworkPaths(assetsDirectory: string): Table[string, string] =
  ## Resolve game artwork locally. Only Knobby original art ships in the repository.
  let pack = getHomeDir() / "Documents/Projects/FFXIV/ffxiv_assets/assets"
  var files: Table[string, string]
  for folder in ["actions_traits", "class_job_icons", "mount_minions"]:
    for path in walkDirRec(pack / folder):
      if path.endsWith(".png"): files[path.extractFilename()] = path
  for name in ffxivArtworkNames():
    result[name] = assetsDirectory / (name & ".png")
  for (art, file) in UtilityIcons:
    result["ffxiv/" & art] = files[file & ".png"]
  for jobs in [@FfxivHealerJobs, @FfxivMeleeJobs, @FfxivRangedJobs, @FfxivCrafterJobs]:
    for job in jobs:
      let filename = job.title.replace(" ", "") & ".png"
      if filename in files: result[job.art] = files[filename]
  for name, path in result:
    if not fileExists(path):
      raise newException(IOError, "Missing FFXIV icon for " & name & " at " & path)

proc main() =
  ## Import FFXIV artwork and install or upgrade the FFXIV submenu hierarchy live.
  var
    apply = false
    refresh = false
    bindingsReady = true
    assetsDirectory = DefaultAssetsDirectory
  for arg in commandLineParams():
    if arg == "--apply":
      apply = true
    elif arg == "--refresh":
      refresh = true
    elif arg == "--pending":
      bindingsReady = false
    else:
      assetsDirectory = absolutePath(arg)
  if not apply:
    quit("Usage: setup_ffxiv_buttons --apply [--pending] [--refresh] [ASSETS_DIRECTORY]", 2)

  let
    homeDir = getHomeDir().strip(leading = false, chars = {'/'})
    current = requireConfigResult(requestConfig("config.get"))["envelope"]["config"]
  var previewArt = initTable[string, string]()
  for name in ffxivArtworkNames():
    previewArt[name] = "assets/" & name.extractFilename() & ".png"
  if not refresh:
    let preview = installFfxivMenu(current, previewArt, homeDir = homeDir, bindingsReady = bindingsReady)
    if preview == current:
      echo "FFXIV menu is already up to date; existing edits were preserved."
      return

  var artwork = initTable[string, string]()
  for name, path in artworkPaths(assetsDirectory):
    artwork[name] = runConfigOperation("config.importAsset", %*{"source": path})["path"].getStr()

  let envelope = requireConfigResult(requestConfig("config.get"))["envelope"]
  envelope["config"] = installFfxivMenu(envelope["config"], artwork, homeDir = homeDir,
    refresh = refresh, bindingsReady = bindingsReady)
  echo runConfigOperation("config.apply", %*{"envelope": envelope})

when isMainModule:
  main()
