import
  std/[json, tables],
  ./button_config

const
  MonolabMenuId* = "monolab"
  MonolabRootKey* = 9
  MonolabStaticArtwork* = ["monolab/menu"]
  CieldalaesButton = (key: 11, title: "Cieldalaes", kind: "hippoCieldalaes", prefix: "monolab/cieldalaes")
  FastAbsorbButton* = (key: 12, title: "Fast Absorb", kind: "switchyardFastAbsorb", prefix: "monolab/fast-absorb")
  AfterDarkButton* = (key: 13, title: "After Dark", kind: "afterDark", prefix: "monolab/after-dark")
  MonolabControls* = [
    CieldalaesButton,
    AfterDarkButton,
    (key: 2, title: "Racha HS", kind: "comfyRachaHighSteel", prefix: "monolab/racha-hs"),
    (key: 3, title: "Racha Azem", kind: "comfyRachaAzem", prefix: "monolab/racha-azem"),
    (key: 7, title: "Monofuel HS", kind: "comfyMonofuelHighSteel", prefix: "monolab/monofuel-hs"),
    (key: 8, title: "Monofuel Azem", kind: "comfyMonofuelAzem", prefix: "monolab/monofuel-azem"),
  ]
  MonolabStateSuffixes* = ["", "running", "ready", "unavailable"]
  FastAbsorbStates* = ["running", "ready", "paused", "unavailable"]

proc monolabArtworkNames*(): seq[string] =
  ## List every artwork asset name needed by the Monolab submenu.
  for name in MonolabStaticArtwork:
    result.add(name)
  for control in MonolabControls:
    result.add(control.prefix)
    for state in ["running", "ready", "unavailable"]:
      result.add(control.prefix & "-" & state)
  result.add(FastAbsorbButton.prefix)
  for state in FastAbsorbStates:
    result.add(FastAbsorbButton.prefix & "-" & state)

proc staticFace(key: int, title: string, action: JsonNode, image: string): JsonNode =
  %*{"key": key, "title": title, "action": action,
    "visual": {"image": image, "showTitle": false}}

proc statefulFace(key: int, title, kind, prefix: string, artwork: Table[string, string],
    states: openArray[string] = ["running", "ready", "unavailable"]): JsonNode =
  var stateNodes = newJObject()
  for state in states:
    stateNodes[state] = %artwork[prefix & "-" & state]
  %*{"key": key, "title": title, "customLogic": true,
    "action": {"kind": kind},
    "visual": {
      "image": artwork[prefix],
      "showTitle": false,
      "states": stateNodes
    }}

proc findExistingHippoTurbo(rootMenu: JsonNode): JsonNode =
  for button in rootMenu["deck"]:
    if button{"action"}{"kind"}.getStr() == "hippoTurbo":
      return parseJson($button)
  nil

proc installMonolabMenu*(source: JsonNode, artwork: Table[string, string],
    refreshArtwork = false): JsonNode =
  ## Add Monolab controls without replacing other pages, MIDI bindings, or an occupied Home entry.
  result = parseJson($source)
  var root, existing: JsonNode
  for menu in result["menus"]:
    if menu["id"].getStr() == result["root"].getStr(): root = menu
    if menu["id"].getStr() == MonolabMenuId: existing = menu
  if root.isNil: raise newException(ValueError, "Home menu is missing.")
  let action = %*{"kind": "menu", "menu": MonolabMenuId, "target": "deck"}
  var slot = -1
  for index, button in root["deck"].elems:
    if button["key"].getInt() == MonolabRootKey:
      slot = index
      if button["action"] != action and button["action"]{"kind"}.getStr() != "none":
        raise newException(ValueError, "Home key 9 is occupied; refusing to replace it.")
  if not existing.isNil:
    if slot < 0 or root["deck"][slot]["action"] != action:
      raise newException(ValueError, "An unrelated Monolab menu already exists.")
    let ciel = CieldalaesButton
    var installed, occupied: bool
    for button in existing["deck"]:
      if button{"action"}{"kind"}.getStr() == ciel.kind: installed = true
      if button["key"].getInt() == ciel.key: occupied = true
    if not installed:
      if occupied: raise newException(ValueError, "Monolab key 11 is occupied.")
      existing["deck"].add(statefulFace(ciel.key, ciel.title, ciel.kind, ciel.prefix, artwork))
    let absorb = FastAbsorbButton
    var absorbInstalled, absorbOccupied: bool
    for button in existing["deck"]:
      if button{"action"}{"kind"}.getStr() == absorb.kind: absorbInstalled = true
      if button["key"].getInt() == absorb.key: absorbOccupied = true
    if not absorbInstalled:
      if absorbOccupied: raise newException(ValueError, "Monolab key 12 is occupied.")
      existing["deck"].add(statefulFace(absorb.key, absorb.title, absorb.kind, absorb.prefix,
        artwork, FastAbsorbStates))
    let afterDark = AfterDarkButton
    var afterDarkInstalled, afterDarkOccupied: bool
    for button in existing["deck"]:
      if button{"action"}{"kind"}.getStr() == afterDark.kind: afterDarkInstalled = true
      if button["key"].getInt() == afterDark.key: afterDarkOccupied = true
    if not afterDarkInstalled:
      if afterDarkOccupied: raise newException(ValueError, "Monolab key 13 is occupied.")
      existing["deck"].add(statefulFace(afterDark.key, afterDark.title, afterDark.kind,
        afterDark.prefix, artwork))
    if refreshArtwork:
      let rootVisual = root["deck"][slot]{"visual"}
      if not rootVisual.isNil and rootVisual.kind == JObject:
        rootVisual["image"] = %artwork["monolab/menu"]
      for button in existing["deck"]:
        let kind = button{"action"}{"kind"}.getStr()
        for control in MonolabControls:
          if kind == control.kind:
            let visual = button{"visual"}
            if not visual.isNil and visual.kind == JObject:
              if visual{"states"}.isNil or visual["states"].kind != JObject:
                visual["states"] = newJObject()
              visual["image"] = %artwork[control.prefix]
              visual["states"]["running"] = %artwork[control.prefix & "-running"]
              visual["states"]["ready"] = %artwork[control.prefix & "-ready"]
              visual["states"]["unavailable"] = %artwork[control.prefix & "-unavailable"]
        if kind == absorb.kind:
          let visual = button{"visual"}
          if not visual.isNil and visual.kind == JObject:
            if visual{"states"}.isNil or visual["states"].kind != JObject:
              visual["states"] = newJObject()
            visual["image"] = %artwork[absorb.prefix]
            for state in FastAbsorbStates:
              visual["states"][state] = %artwork[absorb.prefix & "-" & state]
  else:
    let home = parseJson($buttonAt(result, "deck-navigation", "deck", 1))
    let toggle = parseJson($buttonAt(result, "obs", "deck", 5))
    if home["action"] != %*{"kind": "menu", "menu": result["root"], "target": "deck"} or
        toggle["action"]{"kind"}.getStr() != "deckMenu":
      raise newException(ValueError, "Monolab requires the existing Home1/Menu5 navigation.")
    var deck = @[home, toggle]
    for control in MonolabControls:
      deck.add(statefulFace(control.key, control.title, control.kind, control.prefix, artwork))
    deck.add(statefulFace(FastAbsorbButton.key, FastAbsorbButton.title, FastAbsorbButton.kind,
      FastAbsorbButton.prefix, artwork, FastAbsorbStates))
    let existingTurbo = findExistingHippoTurbo(root)
    if not existingTurbo.isNil:
      existingTurbo["key"] = %6
      deck.add(existingTurbo)
    result["menus"].add(%*{"id": MonolabMenuId, "title": "Monolab", "mixer": [], "deck": deck})
    let entry = staticFace(MonolabRootKey, "Monolab", action, artwork["monolab/menu"])
    if slot < 0: root["deck"].add(entry)
    else: root["deck"].elems[slot] = entry
  validateButtonConfig(result)
