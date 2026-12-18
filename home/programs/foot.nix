# foot, a Wayland terminal (Linux, desktop role); Hyprland opens it on
# Alt+Return.
{ pkgs, lib, ... }:
lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
  home.packages = [ pkgs.foot ];

  xdg.configFile."foot/foot.ini".text = ''
    # Since foot 1.25 the palette lives in colors-dark / colors-light; the old
    # [colors] section is a deprecated alias. alpha is the background only:
    # text stays opaque.
    [main]
    font=monospace:size=20

    [colors-dark]
    alpha=0.85
  '';
}
