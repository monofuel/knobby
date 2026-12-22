import
  std/[json, os, tables],
  ./button_config

const
  GamesMenuId* = "games"
  GamesRootKey* = 7
  MinecraftKey* = 7
  SteamVrKey* = 8
  GamesTurboKey* = 14
  MinecraftArtwork* = "games/minecraft"
  SteamVrPrefix* = "games/steamvr"
  SteamVrArtwork* = [SteamVrPrefix, SteamVrPrefix & "-running",
    SteamVrPrefix & "-ready", SteamVrPrefix & "-unavailable"]
  GamesArtwork* = ["games/menu", "games/ffxiv", "games/decompbound", "games/mono-retro",
    "games/back", MinecraftArtwork, SteamVrPrefix, SteamVrPrefix & "-running",
    SteamVrPrefix & "-ready", SteamVrPrefix & "-unavailable"]
  DecompboundDirectory* = "/home/monofuel/Documents/Projects/Sygnosphere/decompbound"
  MonoRetroLauncher* = "/home/monofuel/bin/mono-retro"
  PrismLauncher* = "/home/monofuel/bin/prism"

proc decompboundCommand*(directory = DecompboundDirectory): string =
  ## Run the requested viewport target in its own supported development environment.
  "cd " & quoteShell(directory) & " && exec nix develop --command make libretro-viewport-play"

proc monoRetroCommand*(launcher = MonoRetroLauncher): string =
  ## Reuse the installed native desktop wrapper and its configured library and player.
  "exec " & quoteShell(launcher)

proc minecraftCommand*(launcher = PrismLauncher): string =
  ## Launch the established Wayfolk instance through the pinned Prism Nix wrapper.
  "exec " & quoteShell(launcher) & " --launch wayfolk"

proc gamesFace(key: int, title: string, action: JsonNode, image: string): JsonNode =
  ## Build an ordinary editable key with a labeled native-pixel image.
  %*{"key": key, "title": title, "action": action,
    "visual": {"image": image, "showTitle": false}}

proc statefulSteamVrFace(key: int, artwork: Table[string, string]): JsonNode =
  ## Build the custom-logic SteamVR toggle face with off/pending/on/error artwork.
  %*{"key": key, "title": "SteamVR", "action": {"kind": "steamVr"}, "customLogic": true,
    "visual": {"image": artwork[SteamVrPrefix], "showTitle": false,
      "states": {
        "running": artwork[SteamVrPrefix & "-running"],
        "ready": artwork[SteamVrPrefix & "-ready"],
        "unavailable": artwork[SteamVrPrefix & "-unavailable"]}}}

proc addMinecraftButton(deck: JsonNode, image: string) =
  ## Add the standard launcher once and preserve existing custom controls.
  let action = %*{"kind": "command", "command": minecraftCommand()}
  for button in deck:
    if button["action"] == action: return

  let entry = gamesFace(MinecraftKey, "Minecraft", action, image)
  for index, button in deck.elems:
    if button["key"].getInt() == MinecraftKey:
      if button["action"]{"kind"}.getStr() != "none":
        raise newException(ValueError, "Games key 7 is occupied by another action.")
      deck.elems[index] = entry
      return
  deck.add(entry)

proc addSteamVrButton(deck: JsonNode, artwork: Table[string, string]) =
  ## Add the SteamVR toggle once on Games key 8 and preserve existing custom controls.
  for button in deck:
    if button["action"]{"kind"}.getStr() == "steamVr": return
  let entry = statefulSteamVrFace(SteamVrKey, artwork)
  for index, button in deck.elems:
    if button["key"].getInt() == SteamVrKey:
      if button["action"]{"kind"}.getStr() != "none":
        raise newException(ValueError, "Games key 8 is occupied by another action.")
      deck.elems[index] = entry
      return
  deck.add(entry)

proc addGamesTurbo(deck, home: JsonNode) =
  ## Reuse Home's stateful Turbo control beside Back, preserving any existing placement.
  for button in deck:
    if button["action"]["kind"].getStr() == "hippoTurbo": return
  for button in home:
    if button["action"]["kind"].getStr() == "hippoTurbo":
      for existing in deck:
        if existing["key"].getInt() == GamesTurboKey:
          raise newException(ValueError, "Games key 14 is occupied; refusing to replace it.")
      let turbo = button.copy()
      turbo["key"] = %GamesTurboKey
      deck.add(turbo)
      return

proc refreshDecompboundArtwork*(source: JsonNode, imagePath: string): JsonNode =
  ## Replace only the image of the unique standard Decompbound action, preserving editor changes.
  result = parseJson($source)
  let action = %*{"kind": "command", "command": decompboundCommand()}
  var matches = 0
  for menu in result["menus"]:
    if menu["id"].getStr() == GamesMenuId:
      for button in menu["deck"]:
        if button["action"] == action:
          inc matches
          if not button.hasKey("visual"): button["visual"] = newJObject()
          button["visual"]["image"] = %imagePath
  if matches != 1:
    raise newException(ValueError, "Decompbound needs exactly one standard action; refusing to replace custom controls.")
  validateButtonConfig(result)

proc installGamesMenu*(source: JsonNode, artwork: Table[string, string]): JsonNode =
  ## Add Games without replacing other pages, MIDI bindings or an occupied Home entry.
  result = parseJson($source)
  var root, existing: JsonNode
  for menu in result["menus"]:
    if menu["id"].getStr() == result["root"].getStr(): root = menu
    if menu["id"].getStr() == GamesMenuId: existing = menu
  if root.isNil: raise newException(ValueError, "Home menu is missing.")
  let action = %*{"kind": "menu", "menu": GamesMenuId, "target": "deck"}
  var slot = -1
  for index, button in root["deck"].elems:
    if button["key"].getInt() == GamesRootKey:
      slot = index
      if button["action"] != action and button["action"]{"kind"}.getStr() != "none":
        raise newException(ValueError, "Home key 7 is occupied; refusing to replace it.")
  if not existing.isNil:
    if slot < 0 or root["deck"][slot]["action"] != action:
      raise newException(ValueError, "An unrelated Games menu already exists.")
  else:
    let home = parseJson($buttonAt(result, "deck-navigation", "deck", 1))
    let toggle = parseJson($buttonAt(result, "obs", "deck", 5))
    if home["action"] != %*{"kind": "menu", "menu": result["root"], "target": "deck"} or
        toggle["action"]{"kind"}.getStr() != "deckMenu":
      raise newException(ValueError, "Games requires the existing Home1/Menu5 navigation.")
    existing = %*{"id": GamesMenuId, "title": "Games", "mixer": [], "deck": [
      home, toggle,
      gamesFace(2, "FFXIV", %*{"kind": "ffxiv"}, artwork["games/ffxiv"]),
      gamesFace(3, "Decompbound", %*{"kind": "command", "command": decompboundCommand()}, artwork["games/decompbound"]),
      gamesFace(4, "Mono Retro", %*{"kind": "command", "command": monoRetroCommand()}, artwork["games/mono-retro"]),
      gamesFace(15, "Back", %*{"kind": "back"}, artwork["games/back"])]}
    result["menus"].add(existing)
    let entry = gamesFace(GamesRootKey, "Games", action, artwork["games/menu"])
    if slot < 0: root["deck"].add(entry)
    else: root["deck"].elems[slot] = entry
  addGamesTurbo(existing["deck"], root["deck"])
  addMinecraftButton(existing["deck"], artwork[MinecraftArtwork])
  addSteamVrButton(existing["deck"], artwork)
  validateButtonConfig(result)
