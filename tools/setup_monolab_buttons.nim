import
  std/[json, os, tables],
  knobby/[button_client, monolab_menu]

const DefaultAssetsDirectory = currentSourcePath().parentDir().parentDir() / "assets"

proc main() =
  ## Import Monolab artwork and install the Monolab submenu through the daemon's revision-checked transaction.
  let
    args = commandLineParams()
    refreshArtwork = args == @["--apply", "--refresh-art"]
  if args != @["--apply"] and not refreshArtwork:
    quit("Usage: setup_monolab_buttons --apply [--refresh-art]", 2)
  let current = requireConfigResult(requestConfig("config.get"))["envelope"]["config"]
  var artwork = initTable[string, string]()
  let names = monolabArtworkNames()
  for name in names: artwork[name] = "assets/" & name.extractFilename() & ".png"
  let preview = installMonolabMenu(current, artwork, refreshArtwork = refreshArtwork)
  if preview == current:
    echo "Monolab is already installed; existing edits were preserved."
    return
  for name in names:
    artwork[name] = runConfigOperation("config.importAsset",
      %*{"source": DefaultAssetsDirectory / (name & ".png")})["path"].getStr()
  let envelope = requireConfigResult(requestConfig("config.get"))["envelope"]
  envelope["config"] = installMonolabMenu(envelope["config"], artwork, refreshArtwork = refreshArtwork)
  echo runConfigOperation("config.apply", %*{"envelope": envelope})

when isMainModule:
  main()
