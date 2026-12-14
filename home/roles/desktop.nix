# Machines with a screen: GUI apps, the window manager and its bars. Each WM
# module gates itself on the platform (AeroSpace and SketchyBar on macOS,
# Niri and Waybar on Linux).
{ pkgs, lib, ... }:
{
  imports = [
    ../programs/aerospace.nix
    ../programs/niri.nix
    ../programs/sketchybar.nix
    ../programs/waybar.nix
  ];

  home.packages =
    with pkgs;
    [
      blender
      sioyek
    ]
    # On macOS, nyxt needs webkitgtk, which nixpkgs marks broken there.
    ++ lib.optionals stdenv.hostPlatform.isLinux [ nyxt ];
}
