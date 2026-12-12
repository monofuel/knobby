import
  std/[json, sequtils, strutils, unittest],
  knobby/[audio_status, bindings, midi_events, status],
  ../gui/app/src/observers

proc audioFixture(): JsonNode =
  ## Build a local pactl-shaped fixture without accessing a running audio server.
  %*{
    "sinks": [{"name": "bose", "description": "Bose", "mute": false,
      "volume": {"front-left": {"value_percent": "72%"}, "front-right": {"value_percent": "65%"}}}],
    "sink_inputs": [
      {"properties": {"application.name": "Firefox", "application.process.id": "123", "application.process.binary": "firefox"}, "mute": false,
        "volume": {"front-left": {"value_percent": "25%"}}},
      {"properties": {"application.name": "Firefox", "application.process.id": "124", "application.process.binary": ".firefox-wrapped"}, "mute": true,
        "volume": {"front-left": {"value_percent": "40%"}}},
      {"properties": {"application.name": "Example", "media.role": "game"}, "mute": false, "volume": {}},
      {"properties": {"application.name": "FINAL FANTASY XIV"}, "mute": false, "volume": {}}],
    "sources": [
      {"name": "benq", "description": "BenQ", "mute": true, "volume": {}},
      {"name": "webcam", "description": "Webcam", "mute": false, "volume": {}},
      {"name": "bose.monitor", "description": "Output monitor", "mute": false, "volume": {}}]}

suite "Read-only viewer bindings":
  test "the physical grid contains every note exactly once":
    var notes: seq[int]
    for row in ButtonGrid:
      for note in row: notes.add(note)
    check notes.deduplicate().len == 12
    check ButtonGrid[0] == [12, 9, 6, 3]
    check ButtonGrid[2] == [10, 7, 4, 1]
    check buttonBinding(8).action == ToggleDiscord
    check buttonBinding(11).action == ToggleMicrophones
    check buttonBinding(1).action == Unassigned
    check bindingCatalog()["buttons"].len == 12
    check bindingCatalog()["faders"].len == 4

suite "Daemon viewer status":
  test "positions start unknown and independent held notes are observed":
    var state = emptyMixer()
    check state.faders == [-1, -1, -1, -1]
    state.applyMidi(MidiEvent(kind: NoteOn, note: 12, velocity: 127), 1000)
    state.applyMidi(MidiEvent(kind: NoteOn, note: 1, velocity: 127), 1010)
    state.applyMidi(MidiEvent(kind: NoteOff, note: 12), 1020)
    check not state.held[11]
    check state.held[0]
    check state.lastPressMs[11] == 1000
    check buttonLit(state.held[11], state.lastPressMs[11], 1100)
    check not buttonLit(false, state.lastPressMs[11], 1200)
    state.applyMidi(MidiEvent(kind: NoteOn, note: 1, velocity: 0), 1030)
    check not state.held[0]
    state.applyMidi(MidiEvent(kind: ControlChange, controller: 17, value: 95), 1040)
    check state.faders == [-1, 95, -1, -1]
    check state.faderObserved == [false, true, false, false]

  test "restart and connection boundaries keep positions and clear transient input":
    initializeState("restored", [49, 127, -1, 10])
    check readFaderPositions() == [49, 127, -1, 10]
    check readKnobbyState().mixer.faderObserved == default(array[4, bool])
    setMixerPort("32:0")
    observeMidi([MidiEvent(kind: ControlChange, controller: 16, value: 49),
      MidiEvent(kind: NoteOn, note: 1, velocity: 127)])
    check readKnobbyState().mixer.faderObserved == [true, false, false, false]
    check readKnobbyState().mixer.held[0]
    setMixerPort("")
    let disconnected = readKnobbyState().mixer
    check disconnected.faders == [49, 127, -1, 10]
    check disconnected.faderObserved == default(array[4, bool])
    check disconnected.held == default(array[12, bool])
    check disconnected.lastPressMs == default(array[12, int64])
    setMixerPort("37:0")
    check readFaderPositions() == [49, 127, -1, 10]

  test "initial socket snapshot shows existing knob positions without new movements":
    var mixer = emptyMixer()
    mixer.port = "32:0"
    mixer.faders = [49, 127, -1, -1]
    let snapshot = decodeSnapshot(encodeSnapshot(mixer, "daemon", 99999999))
    let state = viewerState(snapshot)
    check state.faderPosition(0) == 49
    check state.faderPosition(1) == 127
    check state.faderPosition(2) == -1
    check isFresh(100, 101)

  test "captions distinguish remembered and observed positions through disconnects":
    var snapshot = decodeSnapshot(encodeSnapshot(emptyMixer(), "captions", 100))
    snapshot.mixer.faders = [49, -1, 127, 0]
    var state = viewerState(snapshot)
    check state.faderCaption(0) == "Last known 49"
    check state.faderCaption(1) == "Not observed"
    state.snapshot.mixer.port = "32:0"
    state.snapshot.mixer.applyMidi(MidiEvent(kind: ControlChange, controller: 16, value: 49), 101)
    check state.faderCaption(0) == "MIDI 49"
    check state.faderCaption(2) == "Last known 127"
    state.mixerError = "Daemon unavailable"
    check state.faderPosition(0) == 49
    check state.faderCaption(0) == "Last known 49"
    check state.faderPosition(1) == -1

suite "Actual audio observations":
  test "default output preserves differing channel levels and microphone mute":
    let audio = parseAudioStatus($audioFixture(), "bose\n")
    check audio.master.name == "Bose"
    check audio.master.channels == @["front-left 72%", "front-right 65%"]
    check audio.microphones.len == 2
    check audio.microphones[0].muted
    check not audio.microphones[1].muted
    check audio.streams[1].muted
    check audio.streams[1].processBinary == ".firefox-wrapped"
    check "muted" in audio.streams[1].levelText()
    check AudioLevel(name: "Microphone").levelText() == "Volume unavailable"

  test "Chromium-labeled Electron and missing metadata are excluded from the displayed browser targets":
    let fixture = audioFixture()
    fixture["sink_inputs"].add(%*{"properties": {"application.name": "Chromium",
      "application.process.binary": ".Discord-wrapped"}, "volume": {}})
    fixture["sink_inputs"].add(%*{"properties": {"application.name": "Chromium"}, "volume": {}})
    fixture["sink_inputs"].add(%*{"properties": {"application.name": "Chromium",
      "application.process.binary": ".chromium-wrapped"}, "volume": {}})
    let audio = parseAudioStatus($fixture, "bose")
    check audio.streams[4].processBinary == ".Discord-wrapped"
    check not audio.streams[4].matchesFader(17, false)
    check not audio.streams[5].matchesFader(17, false)
    check audio.streams[6].matchesFader(17, false)
    check audio.streams.filterIt(it.matchesFader(17, false)).len == 3
