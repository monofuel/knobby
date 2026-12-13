## Pure Stream Deck Racha submenu definition and additive config installer.

import
  std/[json, tables],
  ./button_config

const
  RachaMenuId* = "racha"
  RachaRootKey* = 10
  RachaCtlPath = "/home/monofuel/.local/bin/racha-desktop-ctl"
  RachaStaticArtwork* = [
    "racha/menu", "racha/quip",
    "racha/outfit-monk", "racha/outfit-sage", "racha/outfit-sage-w",
    "racha/outfit-gather", "racha/outfit-small", "racha/outfit-next"
  ]
  RachaDesktopPrefix* = "racha/desktop"
  RachaGardenPrefix* = "racha/garden"
  RachaGardenKey* = 4
  RachaOutfitButtons* = [
    (key: 6, title: "Monk", cmd: RachaCtlPath & " cmd outfit 05", art: "racha/outfit-monk"),
    (key: 7, title: "Sage", cmd: RachaCtlPath & " cmd outfit 02", art: "racha/outfit-sage"),
    (key: 8, title: "Sage+W", cmd: RachaCtlPath & " cmd outfit 01", art: "racha/outfit-sage-w"),
    (key: 9, title: "Gather", cmd: RachaCtlPath & " cmd outfit 04", art: "racha/outfit-gather"),
    (key: 10, title: "Small+G", cmd: RachaCtlPath & " cmd outfit 06", art: "racha/outfit-small"),
    (key: 11, title: "Next", cmd: RachaCtlPath & " cmd outfit-next", art: "racha/outfit-next")
  ]

proc rachaArtworkNames*(): seq[string] =
  ## List every artwork asset name required by the Racha Stream Deck submenu.
  for name in RachaStaticArtwork:
    result.add(name)
  for prefix in [RachaDesktopPrefix, RachaGardenPrefix]:
    result.add(prefix)
    result.add(prefix & "-running")
    result.add(prefix & "-ready")
    result.add(prefix & "-unavailable")

proc staticFace(key: int, title: string, action: JsonNode, image: string): JsonNode =
  ## Construct a standard static Stream Deck button face JSON object.
  %*{"key": key, "title": title, "action": action,
    "visual": {"image": image, "showTitle": false}}

proc statefulDesktopFace(key: int, artwork: Table[string, string]): JsonNode =
  ## Construct the live-polled Racha Desktop start/stop toggle button face.
  %*{"key": key, "title": "Racha Mate", "customLogic": true,
    "action": {"kind": "rachaDesktop"},
    "visual": {
      "image": artwork[RachaDesktopPrefix],
      "showTitle": false,
      "states": {
        "running": artwork[RachaDesktopPrefix & "-running"],
        "ready": artwork[RachaDesktopPrefix & "-ready"],
        "unavailable": artwork[RachaDesktopPrefix & "-unavailable"]
      }
    }}

proc statefulGardenFace(key: int, artwork: Table[string, string]): JsonNode =
  ## Construct the live-polled 3-monitor Japanese garden wallpaper toggle button face.
  %*{"key": key, "title": "Garden", "customLogic": true,
    "action": {"kind": "rachaGarden"},
    "visual": {
      "image": artwork[RachaGardenPrefix],
      "showTitle": false,
      "states": {
        "running": artwork[RachaGardenPrefix & "-running"],
        "ready": artwork[RachaGardenPrefix & "-ready"],
        "unavailable": artwork[RachaGardenPrefix & "-unavailable"]
      }
    }}

proc refreshStatefulButton(button: JsonNode, prefix: string, artwork: Table[string, string],
    refreshArtwork: bool) =
  ## Ensure a stateful toggle button has its pending running face and refreshed artwork when requested.
  let visual = button{"visual"}
  if not visual.isNil and visual.kind == JObject:
    if visual{"states"}.isNil or visual["states"].kind != JObject:
      visual["states"] = newJObject()
    if refreshArtwork or not visual["states"].hasKey("running"):
      visual["states"]["running"] = %artwork[prefix & "-running"]
    if refreshArtwork:
      visual["image"] = %artwork[prefix]
      visual["states"]["ready"] = %artwork[prefix & "-ready"]
      visual["states"]["unavailable"] = %artwork[prefix & "-unavailable"]

proc installRachaMenu*(source: JsonNode, artwork: Table[string, string],
    refreshArtwork = false): JsonNode =
  ## Add the Racha Desktop submenu on Home key 10 without touching other pages or occupied keys.
  result = parseJson($source)
  var root, existing: JsonNode
  for menu in result["menus"]:
    if menu["id"].getStr() == result["root"].getStr(): root = menu
    if menu["id"].getStr() == RachaMenuId: existing = menu
  if root.isNil: raise newException(ValueError, "Home menu is missing.")
  let action = %*{"kind": "menu", "menu": RachaMenuId, "target": "deck"}
  var slot = -1
  for index, button in root["deck"].elems:
    if button["key"].getInt() == RachaRootKey:
      slot = index
      if button["action"] != action and button["action"]{"kind"}.getStr() != "none":
        raise newException(ValueError, "Home key 10 is occupied; refusing to replace it.")
  if not existing.isNil:
    if slot < 0 or root["deck"][slot]["action"] != action:
      raise newException(ValueError, "An unrelated Racha menu already exists.")
    var filtered = newJArray()
    for button in existing["deck"]:
      if button{"action"}{"kind"}.getStr() != "back":
        filtered.add(button)
    existing["deck"] = filtered
    if refreshArtwork:
      let rootVisual = root["deck"][slot]{"visual"}
      if not rootVisual.isNil and rootVisual.kind == JObject:
        rootVisual["image"] = %artwork["racha/menu"]
    var gardenSlot = -1
    var hasGarden = false
    for index, button in existing["deck"].elems:
      let kind = button{"action"}{"kind"}.getStr()
      if kind == "rachaDesktop":
        refreshStatefulButton(button, RachaDesktopPrefix, artwork, refreshArtwork)
      elif kind == "rachaGarden":
        hasGarden = true
        refreshStatefulButton(button, RachaGardenPrefix, artwork, refreshArtwork)
      elif refreshArtwork and kind == "command":
        let cmd = button{"action"}{"command"}.getStr()
        let visual = button{"visual"}
        if not visual.isNil and visual.kind == JObject:
          if cmd == RachaCtlPath & " cmd quip":
            visual["image"] = %artwork["racha/quip"]
          else:
            for outfit in RachaOutfitButtons:
              if cmd == outfit.cmd:
                visual["image"] = %artwork[outfit.art]
                break
      if button{"key"}.getInt() == RachaGardenKey:
        gardenSlot = index
    if not hasGarden:
      if gardenSlot < 0:
        existing["deck"].add(statefulGardenFace(RachaGardenKey, artwork))
      elif existing["deck"][gardenSlot]{"action"}{"kind"}.getStr() == "none":
        existing["deck"].elems[gardenSlot] = statefulGardenFace(RachaGardenKey, artwork)
  else:
    let home = parseJson($buttonAt(result, "deck-navigation", "deck", 1))
    let toggle = parseJson($buttonAt(result, "obs", "deck", 5))
    if home["action"] != %*{"kind": "menu", "menu": result["root"], "target": "deck"} or
        toggle["action"]{"kind"}.getStr() != "deckMenu":
      raise newException(ValueError, "Racha menu requires the existing Home1/Menu5 navigation.")
    var deck = @[
      home,
      statefulDesktopFace(2, artwork),
      staticFace(3, "Quip", %*{"kind": "command", "command": RachaCtlPath & " cmd quip"}, artwork["racha/quip"]),
      statefulGardenFace(RachaGardenKey, artwork),
      toggle
    ]
    for outfit in RachaOutfitButtons:
      deck.add(staticFace(outfit.key, outfit.title, %*{"kind": "command", "command": outfit.cmd}, artwork[outfit.art]))
    result["menus"].add(%*{"id": RachaMenuId, "title": "Racha", "mixer": [], "deck": deck})
    let entry = staticFace(RachaRootKey, "Racha", action, artwork["racha/menu"])
    if slot < 0: root["deck"].add(entry)
    else: root["deck"].elems[slot] = entry
  validateButtonConfig(result)
