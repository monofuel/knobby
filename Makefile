NIM ?= nim
MAKEFLAGS += --jobs=4
COMMON = Makefile $(wildcard src/knobby/*.nim nim.cfg) config.nims flake.nix flake.lock
GUI = $(wildcard gui/app/src/*.nim) gui/app/config.nims gui/nim.cfg gui/app/nimby.lock
NAMES = knobby knobby-assets knobby-spotify knobby-gui knobby-overlay knobby-vr knobby-obs knobby-obs-setup knobby-obs-shared-setup

.PHONY: all test
all: $(addprefix build/libexec/,$(NAMES))

define compile
	@mkdir -p $(@D)
	$(NIM) c -o:$@ $<
endef

build/libexec/knobby: src/knobby.nim $(COMMON)
	$(compile)
build/libexec/knobby-assets: tools/prepare_button_media.nim $(COMMON)
	$(compile)
build/libexec/knobby-spotify: tools/knobby_spotify.nim $(COMMON)
	$(compile)
build/libexec/knobby-gui: gui/app/src/knobby_gui.nim $(COMMON) $(GUI)
	$(compile)
build/libexec/knobby-overlay: gui/app/src/knobby_overlay.nim $(COMMON) $(GUI)
	$(compile)
build/libexec/knobby-vr: gui/app/src/knobby_vr.nim $(COMMON) $(GUI)
	$(compile)
build/libexec/knobby-obs: gui/app/tools/knobby_obs.nim $(COMMON) $(GUI)
	$(compile)
build/libexec/knobby-obs-setup: gui/app/tools/setup_obs.nim $(COMMON) $(GUI)
	$(compile)
build/libexec/knobby-obs-shared-setup: gui/app/tools/setup_obs_shared.nim $(COMMON) $(GUI)
	$(compile)

test:
	$(NIM) r tests/test.nim
