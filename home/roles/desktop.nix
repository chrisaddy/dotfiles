# Machines with a screen: GUI apps, the window manager and its bars. Each WM
# module gates itself on the platform (AeroSpace and SketchyBar on macOS,
# Hyprland, ratspace and Waybar on Linux).
args@{
  pkgs,
  lib,
  hasRole,
  ...
}:
let
  isLinux = pkgs.stdenv.hostPlatform.isLinux;
  systemFirefox = args.osConfig.programs.firefox.enable or false;

  # surfer (the `surfer` flake input) is the default browser; Firefox stays
  # as the second one. On macOS, Home Manager puts surfer.app in
  # ~/Applications/Home Manager Apps; pick it once in System Settings,
  # Desktop & Dock, Default web browser.
  surfer = (args.surfer or { }).packages.${pkgs.stdenv.hostPlatform.system}.surfer or null;

  # `tv movie.mkv [go2tv flags]` casts a file to the living-room Samsung TV.
  # The TV ignores SSDP searches, so this goes to its DLNA renderer directly.
  # TV_URL overrides the address if the router hands the TV a new one.
  tv = pkgs.writeShellApplication {
    name = "tv";
    runtimeInputs = [ pkgs.go2tv ];
    text = ''
      if [ $# -lt 1 ] || [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
        echo "usage: tv <file> [go2tv flags, e.g. -s subs.srt, -tc]" >&2
        exit 1
      fi
      file=$1
      shift
      exec go2tv -t "''${TV_URL:-http://192.168.1.170:9197/dmr}" -v "$file" "$@"
    '';
  };
in
{
  imports = [
    ../programs/aerospace.nix
    ../programs/foot.nix
    ../programs/hyprland.nix
    ../programs/ratspace.nix
    ../programs/rofi.nix
    ../programs/sketchybar.nix
    ../programs/waybar.nix
  ];

  home.packages =
    with pkgs;
    [
    ]
    # DLNA casting to the TV; thunk opens its media port (hosts/thunk).
    # Chris's only (the hyperprior role).
    ++ lib.optionals (isLinux && hasRole "hyperprior") [
      go2tv
      tv
    ]
    ++ lib.optional (surfer != null) surfer
    ++ lib.optional (isLinux && !systemFirefox) firefox;

  home.sessionVariables = lib.mkIf isLinux {
    BROWSER = "surfer";
  };

  # A cursor theme for every Linux session. Hyprland falls back to a
  # built-in cursor, but ratspace has none and stops at login without one.
  # This links Adwaita into ~/.icons (default/ inherits it) and sets
  # XCURSOR_THEME, and GTK apps use it too.
  home.pointerCursor = lib.mkIf isLinux {
    enable = true;
    package = pkgs.adwaita-icon-theme;
    name = "Adwaita";
    size = 24;
    gtk.enable = true;
  };

  xdg.mimeApps = lib.mkIf isLinux {
    enable = true;
    defaultApplications = lib.genAttrs [
      "text/html"
      "application/xhtml+xml"
      "x-scheme-handler/http"
      "x-scheme-handler/https"
    ] (_: [ "surfer.desktop" "firefox.desktop" ]);
  };
}
