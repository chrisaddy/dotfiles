# ratspace (https://github.com/orhun/ratspace): a terminal-first Wayland
# compositor with a built-in multiplexer. Not in nixpkgs; the source is the
# `ratspace` flake input (`nix flake update ratspace` moves it).
#
# Built with the `tty` feature, so `ratspace --tty` runs on a VT through
# libseat/logind, which is how the greeter session starts it.
{
  lib,
  rustPlatform,
  pkg-config,
  makeWrapper,
  wayland,
  libxkbcommon,
  libinput,
  libgbm,
  libdrm,
  seatd,
  systemdLibs,
  fontconfig,
  libGL,
  src,
}:
rustPlatform.buildRustPackage {
  pname = "ratspace";
  version = "0.1.0-unstable-${src.lastModifiedDate or "unknown"}";
  inherit src;

  cargoLock.lockFile = "${src}/Cargo.lock";

  patches = [
    # Upstream reads the config from its own checkout (CARGO_MANIFEST_DIR),
    # which is a build directory here; read ~/.config/ratspace instead.
    ./xdg-config.patch
    # - Lays panes out below the exclusive zone of top layer surfaces, so
    #   waybar no longer covers the first rows (upstream ignores the zone).
    # - Maps the pointer through the same fit-into-pane transform used to draw
    #   app windows; upstream skipped it, so clicks landed off by the CSD
    #   shadow and scale (Firefox links and buttons missed).
    # - Sends tiled and activated states, so apps drop CSD shadows and draw
    #   themselves as focused.
    ./panel-room-and-app-input.patch
    # Adds an `Exec` action: a binding with a `command` list runs it in the
    # background, with the panes' environment, and its windows open in the
    # active pane. Upstream bindings can only trigger built-in actions.
    ./exec-binding.patch
  ];

  # Upstream turns on tap-to-click for every touchpad, and libinput 1.33's tap
  # code aborts the compositor (assertion in tp_tap_handle_state) when a palm
  # rests on the touchpad edge, which logs you out. hyprland.nix turns tapping off
  # for the same reason. Click with the touchpad button instead.
  postPatch = ''
    substituteInPlace src/output/tty.rs \
      --replace-fail 'config_tap_set_enabled(true)' 'config_tap_set_enabled(false)'
  '';

  buildFeatures = [ "tty" ];

  nativeBuildInputs = [
    pkg-config
    makeWrapper
  ];
  buildInputs = [
    wayland
    libxkbcommon
    libinput
    libgbm
    libdrm
    seatd
    systemdLibs
    fontconfig
  ];

  # The tests open PTYs and fonts, which the sandbox lacks.
  doCheck = false;

  # EGL, libwayland and xkbcommon are loaded with dlopen at run time.
  postFixup = ''
    wrapProgram $out/bin/ratspace \
      --prefix LD_LIBRARY_PATH : ${
        lib.makeLibraryPath [
          libGL
          wayland
          libxkbcommon
        ]
      }
  '';

  meta = {
    description = "Terminal-first desktop environment with a built-in multiplexer";
    homepage = "https://github.com/orhun/ratspace";
    license = with lib.licenses; [
      mit
      asl20
    ];
    platforms = lib.platforms.linux;
    mainProgram = "ratspace";
  };
}
