import
  std/[os, osproc, strutils]

const
  RepoDirectory = currentSourcePath().parentDir().parentDir()
  Programs = ["knobby", "knobby-assets", "knobby-spotify", "knobby-gui", "knobby-overlay",
    "knobby-vr", "knobby-obs", "knobby-obs-setup", "knobby-obs-shared-setup"]

proc run(args: seq[string]) =
  ## Run a build or installation command and propagate its failure.
  let process = startProcess(args[0], args = args[1..^1], options = {poUsePath, poParentStreams})
  defer: process.close()
  let code = process.waitForExit()
  if code != 0: raise newException(IOError, args[0] & " exited with status " & $code)

proc replaceFile(source, destination: string): bool =
  ## Atomically replace changed bytes, keeping running processes on their existing inode.
  if fileExists(destination) and readFile(source) == readFile(destination): return false
  copyFile(source, destination & ".new")
  setFilePermissions(destination & ".new", getFilePermissions(source))
  moveFile(destination & ".new", destination)
  true

proc writeLauncher(path, binary: string) =
  ## Retain the development shell's rooted runtime tools and libraries in a normal launcher.
  var script = "#!/bin/sh\nexport PATH=" & quoteShell(getEnv("PATH")) &
    "\nexport LD_LIBRARY_PATH=" & quoteShell(getEnv("LD_LIBRARY_PATH"))
  let driPath = getEnv("LIBGL_DRIVERS_PATH")
  if driPath.len > 0:
    script.add("\nexport LIBGL_DRIVERS_PATH=" & quoteShell(driPath))
  script.add("\nexec " & quoteShell(binary) & " \"$@\"\n")
  writeFile(path & ".new", script)
  setFilePermissions(path & ".new", {fpUserRead, fpUserWrite, fpUserExec, fpGroupRead, fpGroupExec, fpOthersRead, fpOthersExec})
  moveFile(path & ".new", path)

proc main() =
  ## Build incrementally with Nim and install changed executables without running test laboratories.
  if getEnv("IN_NIX_SHELL").len == 0:
    raise newException(ValueError, "Run nix develop --command nim r tools/install.nim.")
  let
    root = getHomeDir() / ".local/share/knobby"
    package = root / "local"
    share = package / "share/knobby"
    current = root / "current"
    units = getHomeDir() / ".config/systemd/user"
    binDir = getHomeDir() / ".local/bin"
    desktop = getHomeDir() / ".local/share/applications"
  setCurrentDir(RepoDirectory)
  run(@["make", "all"])
  for path in [package / "bin", package / "libexec", share, units, binDir, desktop]: createDir(path)
  run(@["nix", "build", ".#devShells.x86_64-linux.default", "--out-link", root / "environment"])
  let
    pluginRoot = getConfigDir() / "obs-studio/plugins/linux-pipewire-audio"
    marker = pluginRoot / ".knobby-managed"
  if dirExists(pluginRoot) and not fileExists(marker):
    raise newException(IOError, "An unmanaged OBS audio plugin already exists: " & pluginRoot)
  run(@["nix", "build", ".#obs-audio-plugin", "--out-link", share / "obs-audio-plugin"])
  createDir(pluginRoot / "bin/64bit")
  for (source, destination) in [
      (share / "obs-audio-plugin/lib/obs-plugins/linux-pipewire-audio.so", pluginRoot / "bin/64bit/linux-pipewire-audio.so"),
      (share / "obs-audio-plugin/share/obs/obs-plugins/linux-pipewire-audio", pluginRoot / "data")]:
    if symlinkExists(destination): removeFile(destination)
    elif fileExists(destination) or dirExists(destination):
      raise newException(IOError, "Refusing to replace an unrelated plugin file: " & destination)
    createSymlink(source, destination)
  writeFile(marker, "Knobby manages these plugin links.\n")
  var
    restartDaemon = false
    restartVr = false
  for name in Programs:
    let changed = replaceFile(RepoDirectory / "build/libexec" / name, package / "libexec" / name)
    if changed and name in ["knobby", "knobby-obs"]: restartDaemon = true
    if changed and name == "knobby-vr": restartVr = true
    writeLauncher(package / "bin" / name, package / "libexec" / name)
    let launcher = binDir / name
    if symlinkExists(launcher): removeFile(launcher)
    elif fileExists(launcher): raise newException(IOError, "Refusing to replace an unrelated launcher: " & launcher)
    createSymlink(package / "bin" / name, launcher)
  discard replaceFile(RepoDirectory / "gui/app/assets/DejaVuSans.ttf", share / "DejaVuSans.ttf")
  for kind, directory in walkDir(RepoDirectory / "assets"):
    if kind == pcDir: copyDir(directory, share / (directory.lastPathPart & "-icons"))
  for name in ["knobby.service", "knobby-gui.service", "knobby-overlay.service", "knobby-vr.service"]:
    discard replaceFile(RepoDirectory / "docs" / name, share / name)
    discard replaceFile(RepoDirectory / "docs" / name, units / name)
  discard replaceFile(RepoDirectory / "docs/knobby-gui.desktop", share / "knobby-gui.desktop")
  discard replaceFile(RepoDirectory / "docs/knobby-gui.desktop", desktop / "knobby.desktop")
  if symlinkExists(current) and expandSymlink(current).startsWith("/nix/store/") and not symlinkExists(root / "previous"):
    run(@["nix-store", "--add-root", root / "previous", "--indirect", "-r", expandSymlink(current)])
  if not symlinkExists(current) and (dirExists(current) or fileExists(current)):
    raise newException(IOError, "Expected an installation symlink: " & current)
  createSymlink(package, current & ".new")
  moveFile(current & ".new", current)
  run(@["systemctl", "--user", "daemon-reload"])
  run(@["systemctl", "--user", "enable", "knobby.service", "knobby-gui.service", "knobby-vr.service"])
  if restartDaemon: run(@["systemctl", "--user", "restart", "knobby.service"])
  if restartVr: run(@["systemctl", "--user", "restart", "knobby-vr.service"])
  echo "Installed. Existing desktop processes and drafts were preserved."

when isMainModule:
  main()
