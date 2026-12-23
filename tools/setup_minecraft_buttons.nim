import
  std/[json, os, tables],
  ../src/knobby/[button_client, minecraft_menu]

const DefaultAssetsDirectory = currentSourcePath().parentDir().parentDir() / "assets"

proc main() =
  ## Import Minecraft submenu icons and apply the Minecraft submenu via Knobby's config API.
  let args = commandLineParams()
  if args.len notin 1..2 or args[0] != "--apply":
    quit("Usage: setup_minecraft_buttons --apply [ASSETS_DIRECTORY]", 2)
  let
    assetsDirectory = if args.len == 2: absolutePath(args[1]) else: DefaultAssetsDirectory
    current = requireConfigResult(requestConfig("config.get"))["envelope"]["config"]
  var artwork = initTable[string, string]()
  for name in MinecraftMenuArtwork:
    artwork[name] = "assets/" & name.extractFilename() & ".png"
  let preview = installMinecraftMenu(current, artwork)
  if preview == current:
    echo "Minecraft menu is already installed; existing edits were preserved."
    return
  for name in MinecraftMenuArtwork:
    artwork[name] = runConfigOperation("config.importAsset",
      %*{"source": assetsDirectory / (name & ".png")})["path"].getStr()
  let envelope = requireConfigResult(requestConfig("config.get"))["envelope"]
  envelope["config"] = installMinecraftMenu(envelope["config"], artwork)
  echo runConfigOperation("config.apply", %*{"envelope": envelope})

when isMainModule:
  main()
