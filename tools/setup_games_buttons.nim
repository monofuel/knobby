import
  std/[json, os, sequtils, tables],
  knobby/[button_client, games_menu]

const DefaultAssetsDirectory = currentSourcePath().parentDir().parentDir() / "assets"

proc main() =
  ## Import artwork and install Games through the daemon's revision-checked transaction.
  let args = commandLineParams()
  if args != @["--apply"] and args != @["--refresh-decompbound-art"]:
    quit("Usage: setup_games_buttons --apply|--refresh-decompbound-art", 2)
  let refresh = args == @["--refresh-decompbound-art"]
  let
    envelope = requireConfigResult(requestConfig("config.get"))["envelope"]
    current = envelope["config"]
  var artwork = initTable[string, string]()
  let names =
    if refresh: @["games/decompbound"]
    elif current["menus"].getElems().anyIt(it["id"].getStr() == GamesMenuId):
      @[MinecraftArtwork] & @SteamVrArtwork
    else: @GamesArtwork
  for name in names: artwork[name] = "assets/" & name.extractFilename() & ".png"
  let preview = if refresh: refreshDecompboundArtwork(current, artwork["games/decompbound"])
    else: installGamesMenu(current, artwork)
  if preview == current:
    echo "Games is already installed; existing edits were preserved."
    return
  for name in names:
    artwork[name] = runConfigOperation("config.importAsset",
      %*{"source": DefaultAssetsDirectory / (name & ".png")})["path"].getStr()
  envelope["config"] = if refresh: refreshDecompboundArtwork(current, artwork["games/decompbound"])
    else: installGamesMenu(current, artwork)
  echo runConfigOperation("config.apply", %*{"envelope": envelope})

when isMainModule:
  main()
