## Unit tests for the Racha Desktop Stream Deck submenu and stateful control indicator.

import
  std/[json, strutils, tables, unittest],
  knobby/[button_config, controls_state, racha_menu]

proc sampleArtwork(): Table[string, string] =
  ## Build dummy managed asset paths for every Racha submenu artwork key.
  result = initTable[string, string]()
  for name in rachaArtworkNames():
    result[name] = "assets/" & name.replace("/", "-") & ".png"

proc baseConfig(): JsonNode =
  ## Build a minimal valid Home1/Menu5 configuration for Racha menu installation tests.
  %*{"version": 1, "root": "root", "menus": [
    {"id": "root", "title": "Home", "mixer": [], "deck": []},
    {"id": "deck-navigation", "title": "Nav", "mixer": [], "deck": [
      {"key": 1, "title": "Home", "action": {"kind": "menu", "menu": "root", "target": "deck"},
        "visual": {"showTitle": true}},
      {"key": 5, "title": "Menu", "action": {"kind": "deckMenu", "menu": "deck-navigation"},
        "visual": {"showTitle": true}}
    ]},
    {"id": "obs", "title": "OBS", "mixer": [], "deck": [
      {"key": 5, "title": "Menu", "action": {"kind": "deckMenu", "menu": "deck-navigation"},
        "visual": {"showTitle": true}}
    ]}
  ]}

suite "racha menu":
  test "installRachaMenu adds Home key 10 and Racha submenu idempotently":
    let art = sampleArtwork()
    let updated = installRachaMenu(baseConfig(), art)
    check buttonAt(updated, "root", "deck", RachaRootKey)["action"]["menu"].getStr() == RachaMenuId
    let desktopBtn = buttonAt(updated, RachaMenuId, "deck", 2)
    check desktopBtn["action"]["kind"].getStr() == "rachaDesktop"
    check desktopBtn["visual"]["states"]["running"].getStr() == art["racha/desktop-running"]
    check buttonAt(updated, RachaMenuId, "deck", 3)["action"]["kind"].getStr() == "command"
    let gardenBtn = buttonAt(updated, RachaMenuId, "deck", RachaGardenKey)
    check gardenBtn["action"]["kind"].getStr() == "rachaGarden"
    check gardenBtn["visual"]["states"]["running"].getStr() == art["racha/garden-running"]
    check buttonAt(updated, RachaMenuId, "deck", 6)["title"].getStr() == "Monk"
    check buttonAt(updated, RachaMenuId, "deck", 15)["action"]["kind"].getStr() == "none"
    # Second install is an exact no-op.
    check installRachaMenu(updated, art) == updated
    # Existing menu with legacy Back button, missing pending state, or missing key 4 Garden is upgraded cleanly.
    var legacy = parseJson($updated)
    for menu in legacy["menus"]:
      if menu["id"].getStr() == RachaMenuId:
        var filtered = newJArray()
        for btn in menu["deck"]:
          if btn["key"].getInt() == 2:
            btn["visual"]["states"].delete("running")
          if btn["key"].getInt() != RachaGardenKey:
            filtered.add(btn)
        filtered.add(%*{"key": 15, "title": "Back", "action": {"kind": "back"}})
        menu["deck"] = filtered
    var newArt = art
    newArt["racha/menu"] = "assets/new-racha-menu.png"
    newArt["racha/quip"] = "assets/new-racha-quip.png"
    newArt["racha/outfit-monk"] = "assets/new-racha-monk.png"
    let backfilled = installRachaMenu(legacy, newArt, refreshArtwork = true)
    check buttonAt(backfilled, RachaMenuId, "deck", 15)["action"]["kind"].getStr() == "none"
    check buttonAt(backfilled, "root", "deck", RachaRootKey)["visual"]["image"].getStr() ==
      "assets/new-racha-menu.png"
    check buttonAt(backfilled, RachaMenuId, "deck", 3)["visual"]["image"].getStr() ==
      "assets/new-racha-quip.png"
    check buttonAt(backfilled, RachaMenuId, "deck", 6)["visual"]["image"].getStr() ==
      "assets/new-racha-monk.png"
    check buttonAt(backfilled, RachaMenuId, "deck", 2)["visual"]["states"]["running"].getStr() ==
      newArt["racha/desktop-running"]
    check buttonAt(backfilled, RachaMenuId, "deck", RachaGardenKey)["action"]["kind"].getStr() ==
      "rachaGarden"

  test "rachaDesktop and rachaGarden control statuses map running/pending/off/stale accurately":
    let runningObs = RachaDesktopObservation(observed: true, running: true, observedMs: 1000, updatedMs: 1000)
    let pendingStartObs = RachaDesktopObservation(
      observed: true, running: false, pending: ptStarting, pendingUntilMs: 5000, observedMs: 1000, updatedMs: 1000)
    let pendingStopObs = RachaDesktopObservation(
      observed: true, running: true, pending: ptStopping, pendingUntilMs: 5000, observedMs: 1000, updatedMs: 1000)
    let offObs = RachaDesktopObservation(observed: true, running: false, observedMs: 1000, updatedMs: 1000)
    let gardenOn = RachaGardenObservation(observed: true, running: true, observedMs: 1000, updatedMs: 1000)
    let gardenPending = RachaGardenObservation(
      observed: true, running: true, pending: ptStopping, pendingUntilMs: 5000, observedMs: 1000, updatedMs: 1000)
    let gardenOff = RachaGardenObservation(observed: true, running: false, observedMs: 1000, updatedMs: 1000)
    let onControls = controlStatusJson(MicObservation(), DiscordObservation(), 1500,
      rachaDesktop = runningObs, rachaGarden = gardenOn)
    let startControls = controlStatusJson(MicObservation(), DiscordObservation(), 1500,
      rachaDesktop = pendingStartObs, rachaGarden = gardenPending)
    let stopControls = controlStatusJson(MicObservation(), DiscordObservation(), 1500,
      rachaDesktop = pendingStopObs, rachaGarden = gardenOff)
    let offControls = controlStatusJson(MicObservation(), DiscordObservation(), 1500, rachaDesktop = offObs)
    let staleControls = controlStatusJson(MicObservation(), DiscordObservation(), 20_000,
      rachaDesktop = runningObs, rachaGarden = gardenOn)
    check controlVisualState("rachaDesktop", onControls) == "ready"
    check controlVisualState("rachaDesktop", startControls) == "running"
    check "starting" in controlStatusDescription("rachaDesktop", startControls)
    check controlVisualState("rachaDesktop", stopControls) == "running"
    check "stopping" in controlStatusDescription("rachaDesktop", stopControls)
    check controlVisualState("rachaDesktop", offControls) == ""
    check controlVisualState("rachaDesktop", staleControls) == "unavailable"
    check controlVisualState("rachaGarden", onControls) == "ready"
    check controlVisualState("rachaGarden", startControls) == "running"
    check "stopping" in controlStatusDescription("rachaGarden", startControls)
    check controlVisualState("rachaGarden", stopControls) == ""
    check controlVisualState("rachaGarden", staleControls) == "unavailable"
