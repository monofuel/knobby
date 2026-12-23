import
  std/[json, os, tables],
  ./[button_config, games_menu]

const
  MinecraftMenuId* = "minecraft"
  MinecraftGamesKey* = MinecraftKey
  MinecraftSteamVrKey* = 14
  MinecraftBackKey* = 15
  VivecraftConfigRelPath = ".local/share/PrismLauncher/instances/wayfolk/minecraft/config/vivecraft-client-config.json"
  MinecraftMenuArtwork* = [
    "minecraft/menu",
    "minecraft/wayfolk-vr",
    "minecraft/wayfolk-flat",
    "minecraft/wayfolk-dev",
    "minecraft/wayfolk-26-4",
    "minecraft/vanilla",
    "minecraft/monopack",
    "minecraft/work",
    "minecraft/prism"
  ]

proc prismLaunchCommand*(instanceId: string, launcher = PrismLauncher, envPrefix = ""): string =
  ## Build a direct Prism Launcher command for one named Minecraft instance.
  if envPrefix.len > 0:
    envPrefix & " exec " & quoteShell(launcher) & " --launch " & quoteShell(instanceId)
  else:
    "exec " & quoteShell(launcher) & " --launch " & quoteShell(instanceId)

proc prismOpenCommand*(launcher = PrismLauncher): string =
  ## Open the Prism Launcher window without auto-launching an instance.
  "exec " & quoteShell(launcher)

proc wayfolkModeCommand*(enableVr: bool, launcher = PrismLauncher): string =
  ## Set Vivecraft's vrEnabled flag before launching the Wayfolk instance.
  let flag = if enableVr: "true" else: "false"
  "cfg=\"$HOME/" & VivecraftConfigRelPath & "\"; " &
    "[ -f \"$cfg\" ] && sed -i 's/\"vrEnabled\": *\"[^\"]*\"/\"vrEnabled\": \"" & flag & "\"/' \"$cfg\"; " &
    prismLaunchCommand("wayfolk", launcher)

proc minecraftMenuEntries*(launcher = PrismLauncher): seq[tuple[key: int, title, command, art: string]] =
  ## Return the ordered Prism Launcher buttons for the Minecraft submenu.
  @[
    (2, "Wayfolk VR", wayfolkModeCommand(true, launcher), "minecraft/wayfolk-vr"),
    (3, "Wayfolk Flat", wayfolkModeCommand(false, launcher), "minecraft/wayfolk-flat"),
    (4, "Wayfolk Dev", prismLaunchCommand("wayfolk", launcher, "WAYFOLK_DEV=1"), "minecraft/wayfolk-dev"),
    (6, "Wayfolk 26.4", prismLaunchCommand("wayfolk-fabric-26.4", launcher), "minecraft/wayfolk-26-4"),
    (7, "Vanilla 1.20", prismLaunchCommand("wayfolk-vanilla", launcher), "minecraft/vanilla"),
    (8, "Monopack 26", prismLaunchCommand("monopack-2026", launcher), "minecraft/monopack"),
    (9, "Work 1.21.8", prismLaunchCommand("work-1.21.8", launcher), "minecraft/work"),
    (10, "Open Prism", prismOpenCommand(launcher), "minecraft/prism")
  ]

proc minecraftFace(key: int, title: string, action: JsonNode, image: string): JsonNode =
  ## Build an ordinary editable Minecraft button with labeled pixel-art icon.
  %*{"key": key, "title": title, "action": action,
    "visual": {"image": image, "showTitle": false}}

proc addSteamVrShortcut(deck, gamesDeck: JsonNode) =
  ## Reuse Games's stateful SteamVR toggle on key 14 when not already present.
  for button in deck:
    if button["action"]{"kind"}.getStr() == "steamVr":
      return
  for button in gamesDeck:
    if button["action"]{"kind"}.getStr() == "steamVr":
      for existing in deck:
        if existing["key"].getInt() == MinecraftSteamVrKey and
            existing["action"]{"kind"}.getStr() != "none":
          return
      let copyBtn = button.copy()
      copyBtn["key"] = %MinecraftSteamVrKey
      deck.add(copyBtn)
      return

proc installMinecraftMenu*(source: JsonNode, artwork: Table[string, string],
    launcher = PrismLauncher): JsonNode =
  ## Add the Minecraft submenu under Games key 7 with all Prism Launcher options, preserving edits.
  result = parseJson($source)
  var games, existing: JsonNode
  for menu in result["menus"]:
    if menu["id"].getStr() == GamesMenuId: games = menu
    if menu["id"].getStr() == MinecraftMenuId: existing = menu
  if games.isNil:
    raise newException(ValueError, "Minecraft menu requires the Games menu.")

  let
    menuAction = %*{"kind": "menu", "menu": MinecraftMenuId, "target": "deck"}
    legacyAction = %*{"kind": "command", "command": minecraftCommand(launcher)}
  var gamesSlot = -1
  for index, button in games["deck"].elems:
    if button["key"].getInt() == MinecraftGamesKey:
      gamesSlot = index
      let act = button["action"]
      if act != menuAction and act != legacyAction and act{"kind"}.getStr() != "none":
        raise newException(ValueError, "Games key 7 contains a custom action; refusing to replace it.")

  if existing.isNil:
    let
      home = parseJson($buttonAt(result, "deck-navigation", "deck", 1))
      toggle = parseJson($buttonAt(result, "obs", "deck", 5))
      back = parseJson($buttonAt(result, GamesMenuId, "deck", MinecraftBackKey))
    if home["action"] != %*{"kind": "menu", "menu": result["root"], "target": "deck"} or
        toggle["action"]{"kind"}.getStr() != "deckMenu":
      raise newException(ValueError, "Minecraft menu requires Home1/Menu5 navigation.")
    var deck = newJArray()
    deck.add(home)
    deck.add(toggle)
    for (key, title, cmd, art) in minecraftMenuEntries(launcher):
      deck.add(minecraftFace(key, title, %*{"kind": "command", "command": cmd}, artwork[art]))
    addSteamVrShortcut(deck, games["deck"])
    if back["action"]{"kind"}.getStr() == "back":
      deck.add(back)
    existing = %*{"id": MinecraftMenuId, "title": "Minecraft", "mixer": [], "deck": deck}
    result["menus"].add(existing)
  else:
    if gamesSlot < 0 or (games["deck"][gamesSlot]["action"] != menuAction and
        games["deck"][gamesSlot]["action"] != legacyAction):
      raise newException(ValueError, "An unrelated Minecraft menu already exists.")
    for (key, title, cmd, art) in minecraftMenuEntries(launcher):
      let cmdAction = %*{"kind": "command", "command": cmd}
      var
        hasAction = false
        keyIndex = -1
      for index, button in existing["deck"].elems:
        if button["action"] == cmdAction:
          hasAction = true
        if button["key"].getInt() == key:
          keyIndex = index
      if not hasAction:
        if keyIndex >= 0 and existing["deck"][keyIndex]["action"]{"kind"}.getStr() != "none":
          raise newException(ValueError, "Minecraft key " & $key & " is occupied by a custom button.")
        let btn = minecraftFace(key, title, cmdAction, artwork[art])
        if keyIndex >= 0: existing["deck"].elems[keyIndex] = btn
        else: existing["deck"].add(btn)
    addSteamVrShortcut(existing["deck"], games["deck"])

  let entry = minecraftFace(MinecraftGamesKey, "Minecraft", menuAction, artwork["minecraft/menu"])
  if gamesSlot < 0:
    games["deck"].add(entry)
  elif games["deck"][gamesSlot]["action"] != menuAction:
    games["deck"].elems[gamesSlot] = entry

  validateButtonConfig(result)
