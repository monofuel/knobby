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
    check buttonAt(updated, RachaMenuId, "deck", 2)["action"]["kind"].getStr() == "rachaDesktop"
    check buttonAt(updated, RachaMenuId, "deck", 3)["action"]["kind"].getStr() == "command"
    check buttonAt(updated, RachaMenuId, "deck", 6)["title"].getStr() == "Monk"
    check buttonAt(updated, RachaMenuId, "deck", 15)["action"]["kind"].getStr() == "back"
    # Second install is an exact no-op.
    check installRachaMenu(updated, art) == updated

  test "rachaDesktop control status maps running/off/stale accurately":
    let runningObs = RachaDesktopObservation(observed: true, running: true, observedMs: 1000, updatedMs: 1000)
    let offObs = RachaDesktopObservation(observed: true, running: false, observedMs: 1000, updatedMs: 1000)
    let onControls = controlStatusJson(MicObservation(), DiscordObservation(), 1500, rachaDesktop = runningObs)
    let offControls = controlStatusJson(MicObservation(), DiscordObservation(), 1500, rachaDesktop = offObs)
    let staleControls = controlStatusJson(MicObservation(), DiscordObservation(), 20_000, rachaDesktop = runningObs)
    check controlVisualState("rachaDesktop", onControls) == "ready"
    check controlVisualState("rachaDesktop", offControls) == ""
    check controlVisualState("rachaDesktop", staleControls) == "unavailable"
