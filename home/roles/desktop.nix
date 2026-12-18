# Machines with a screen: GUI apps, the window manager and its bars. Each WM
# module gates itself on the platform (AeroSpace and SketchyBar on macOS,
# Niri, Hyprland and Waybar on Linux).
args@{ pkgs, lib, ... }:
let
  isLinux = pkgs.stdenv.hostPlatform.isLinux;
  systemFirefox = args.osConfig.programs.firefox.enable or false;
in
{
  imports = [
    ../programs/aerospace.nix
    ../programs/foot.nix
    ../programs/hyprland.nix
    ../programs/niri.nix
    ../programs/rofi.nix
    ../programs/sketchybar.nix
    ../programs/waybar.nix
  ];

  home.packages =
    with pkgs;
    [
    ]
    ++ lib.optional (isLinux && !systemFirefox) firefox;

  home.sessionVariables = lib.mkIf isLinux {
    BROWSER = "firefox";
  };

  xdg.mimeApps = lib.mkIf isLinux {
    enable = true;
    defaultApplications = lib.genAttrs [
      "text/html"
      "application/xhtml+xml"
      "x-scheme-handler/http"
      "x-scheme-handler/https"
    ] (_: [ "firefox.desktop" ]);
  };
}
