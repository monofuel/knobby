## Import Racha Desktop submenu artwork and install the Racha page via knobby's config API.

import
  std/[json, os, tables],
  knobby/[button_client, racha_menu]

const DefaultAssetsDirectory = currentSourcePath().parentDir().parentDir() / "assets"

proc main() =
  ## Import Racha artwork and install the Racha submenu through the daemon's revision-checked transaction.
  let args = commandLineParams()
  if args != @["--apply"]:
    quit("Usage: setup_racha_buttons --apply", 2)
  let current = requireConfigResult(requestConfig("config.get"))["envelope"]["config"]
  var artwork = initTable[string, string]()
  let names = rachaArtworkNames()
  for name in names: artwork[name] = "assets/" & name.extractFilename() & ".png"
  let preview = installRachaMenu(current, artwork)
  if preview == current:
    echo "Racha menu is already installed; existing edits were preserved."
    return
  for name in names:
    artwork[name] = runConfigOperation("config.importAsset",
      %*{"source": DefaultAssetsDirectory / (name & ".png")})["path"].getStr()
  let envelope = requireConfigResult(requestConfig("config.get"))["envelope"]
  envelope["config"] = installRachaMenu(envelope["config"], artwork)
  echo runConfigOperation("config.apply", %*{"envelope": envelope})

when isMainModule:
  main()
