version     = "0.1.0"
author      = "monofuel"
description = "Knobby is a Linux MIDI controller daemon."
license     = "MIT"

srcDir = "src"
bin = @["knobby"]

requires "nim >= 2.0.0"

task test, "Run the regression tests in one executable":
  exec "nim r tests/test.nim"
