{
  description = "knobby development environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.11";
  };

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      obsAudioPlugin = pkgs.obs-studio-plugins.obs-pipewire-audio-capture;
      runtimeTools = with pkgs; [ alsa-utils pulseaudio pipewire wmctrl curl systemd procps ffmpeg-headless util-linux openssh ];
      graphics = with pkgs; [ xorg.libX11 xorg.libXres xorg.libXcursor xorg.libXrandr xorg.libXi
        xorg.libXinerama xorg.libXext libGL dbus mesa util-linux.lib vulkan-loader ];
      pins = builtins.filter (line: line != "")
        (pkgs.lib.splitString "\n" (builtins.readFile ./gui/app/nimby.lock));
      dependencies = map (line:
        let fields = pkgs.lib.splitString " " line;
            revision = builtins.elemAt fields 3;
            repo = pkgs.lib.removeSuffix "/" (pkgs.lib.removePrefix "https://github.com/" (builtins.elemAt fields 2));
            hashes = builtins.fromJSON (builtins.readFile ./nix/dependency-hashes.json);
        in { name = builtins.elemAt fields 0;
          src = pkgs.fetchzip { url = "https://codeload.github.com/${repo}/tar.gz/${revision}";
            extension = "tar.gz";
            hash = hashes.${revision}; }; }
      ) pins;
      dependencyConfig = pkgs.lib.concatMapStringsSep "\n"
        (dep: ''--path:"${dep.src}/src"'') dependencies;
      knobby = pkgs.stdenv.mkDerivation {
        pname = "knobby";
        version = "0.1.0";
        src = self;
        nativeBuildInputs = with pkgs; [ nim gnumake makeWrapper ];
        buildInputs = graphics;
        buildPhase = ''
          runHook preBuild
          export HOME="$TMPDIR/home"
          mkdir -p "$HOME"
          cat > gui/nim.cfg <<'CONFIG'
          # Managed by Nimby
          ${dependencyConfig}
          CONFIG
          make all
          runHook postBuild
        '';
        doCheck = false;
        installPhase = ''
          mkdir -p "$out/bin" "$out/libexec" "$out/share/knobby"
          cp build/libexec/* "$out/libexec/"
          cp gui/app/assets/DejaVuSans.ttf "$out/share/knobby/DejaVuSans.ttf"
          cp -r assets/obs "$out/share/knobby/obs-icons"
          cp -r assets/discord "$out/share/knobby/discord-icons"
          cp -r assets/work "$out/share/knobby/work-icons"
          cp -r assets/navigation "$out/share/knobby/navigation-icons"
          cp -r assets/workflow "$out/share/knobby/workflow-icons"
          cp -r assets/spotify "$out/share/knobby/spotify-icons"
          cp -r assets/games "$out/share/knobby/games-icons"
          cp -r assets/minecraft "$out/share/knobby/minecraft-icons"
          cp -r assets/monolab "$out/share/knobby/monolab-icons"
          cp -r assets/racha "$out/share/knobby/racha-icons"
          ln -s ${obsAudioPlugin} "$out/share/knobby/obs-audio-plugin"
          makeWrapper "$out/libexec/knobby" "$out/bin/knobby" \
            --prefix PATH : "${pkgs.lib.makeBinPath runtimeTools}"
          makeWrapper "$out/libexec/knobby-gui" "$out/bin/knobby-gui" \
            --prefix PATH : "${pkgs.lib.makeBinPath [pkgs.systemd pkgs.zenity]}" \
            --prefix LD_LIBRARY_PATH : "${pkgs.lib.makeLibraryPath graphics}"
          makeWrapper "$out/libexec/knobby-overlay" "$out/bin/knobby-overlay" \
            --prefix LD_LIBRARY_PATH : "${pkgs.lib.makeLibraryPath graphics}"
          makeWrapper "$out/libexec/knobby-vr" "$out/bin/knobby-vr" \
            --prefix LD_LIBRARY_PATH : "/run/opengl-driver/lib:${pkgs.lib.makeLibraryPath graphics}" \
            --set LIBGL_DRIVERS_PATH "/run/opengl-driver/lib/dri:${pkgs.mesa}/lib/dri"
          makeWrapper "$out/libexec/knobby-assets" "$out/bin/knobby-assets" \
            --prefix PATH : "${pkgs.lib.makeBinPath [pkgs.ffmpeg-headless]}"
          makeWrapper "$out/libexec/knobby-spotify" "$out/bin/knobby-spotify" \
            --prefix PATH : "${pkgs.lib.makeBinPath [pkgs.curl pkgs.systemd]}"
          makeWrapper "$out/libexec/knobby-obs" "$out/bin/knobby-obs" \
            --prefix PATH : "${pkgs.lib.makeBinPath runtimeTools}" \
            --prefix LD_LIBRARY_PATH : "${pkgs.lib.makeLibraryPath [pkgs.xorg.libX11 pkgs.xorg.libXres]}"
          makeWrapper "$out/libexec/knobby-obs-setup" "$out/bin/knobby-obs-setup" \
            --prefix PATH : "${pkgs.lib.makeBinPath runtimeTools}" \
            --prefix LD_LIBRARY_PATH : "${pkgs.lib.makeLibraryPath [pkgs.xorg.libX11]}"
          makeWrapper "$out/libexec/knobby-obs-shared-setup" "$out/bin/knobby-obs-shared-setup" \
            --prefix PATH : "${pkgs.lib.makeBinPath runtimeTools}" \
            --prefix LD_LIBRARY_PATH : "${pkgs.lib.makeLibraryPath [pkgs.xorg.libX11]}"
          cp docs/knobby.service docs/knobby-gui.service docs/knobby-overlay.service \
            docs/knobby-vr.service docs/knobby-gui.desktop "$out/share/knobby/"
          mkdir -p "$out/share/licenses/knobby"
          cp gui/app/assets/DejaVu-LICENSE.txt "$out/share/licenses/knobby/"
          ${pkgs.lib.concatMapStringsSep "\n" (dep: ''
            mkdir -p "$out/share/licenses/${dep.name}"
            for license in ${dep.src}/LICENSE* ${dep.src}/COPYING*; do
              if [ -f "$license" ]; then cp "$license" "$out/share/licenses/${dep.name}/"; fi
            done
          '') dependencies}
        '';
      };
    in {
      packages.${system} = { inherit knobby; default = knobby; obs-audio-plugin = obsAudioPlugin; };
      devShells.${system}.default = pkgs.mkShell {
        name = "knobby-dev";

        buildInputs = with pkgs; [
          nim
          nimble
          gnumake
          alsa-utils
          pulseaudio
          pipewire
          procps
          util-linux
          openssh
          wmctrl
          curl
          systemd
          xorg.libX11
          xorg.libXres
          xorg.libXcursor
          xorg.libXrandr
          xorg.libXi
          xorg.libXinerama
          xorg.libXtst
          xorg.libXext
          libGL
          dbus
          xorg.xorgserver
          mesa
          openbox
          ffmpeg-headless
          zenity
        ];

        LD_LIBRARY_PATH = "/run/opengl-driver/lib:${pkgs.lib.makeLibraryPath (with pkgs; [
          xorg.libX11 xorg.libXres xorg.libXcursor xorg.libXrandr xorg.libXi
          xorg.libXinerama xorg.libXtst xorg.libXext libGL dbus mesa util-linux.lib vulkan-loader
        ])}";
        LIBGL_DRIVERS_PATH = "/run/opengl-driver/lib/dri:${pkgs.mesa}/lib/dri";

        shellHook = ''
          echo "knobby dev shell ready"
          echo "  make                              - incremental Nim build"
          echo "  nim r tests/test.nim               - regression tests"
          echo "  nim r examples/midi_monitor.nim    - monitor Arduino MIDI"
          echo "  nim r examples/audio_outputs.nim   - list audio output streams"
        '';
      };
    };
}
