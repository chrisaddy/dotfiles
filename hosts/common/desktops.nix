# Wayland sessions for a NixOS desktop: niri and Hyprland, plus any other
# session a host enables (thunk adds EWM). greetd/tuigreet on tty1 lists every
# installed session; F3 picks one and --remember-session keeps the choice.
#
# The Home Manager side (niri.nix, hyprland.nix, waybar.nix) reads osConfig,
# so importing this module is all a host needs.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.desktops;
in
{
  options.desktops = {
    defaultSession = lib.mkOption {
      type = lib.types.str;
      default = "niri-session";
      example = "/run/current-system/sw/bin/ewm-session";
      description = "Command tuigreet runs before a session has been remembered.";
    };
    wallpaper = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Image swaybg draws in every session.";
    };
  };

  config = {
    programs.niri.enable = true;

    programs.hyprland = {
      enable = true;
      # Pick "Hyprland (uwsm-managed)" in the greeter. Plain "Hyprland" never
      # reaches graphical-session.target, so waybar and the wallpaper stay off.
      withUWSM = true;
    };

    # Launcher, locker, screenshots and media keys for the niri and Hyprland
    # binds; EWM uses wl-clipboard, brightnessctl and xwayland-satellite.
    environment.systemPackages = with pkgs; [
      fuzzel
      swaylock
      playerctl
      grim
      slurp
      brightnessctl
      wl-clipboard
      xwayland-satellite
    ];
    security.pam.services.swaylock = { };

    services.greetd = {
      enable = true;
      settings.default_session.command = lib.concatStringsSep " " [
        "${pkgs.tuigreet}/bin/tuigreet"
        "--time"
        "--remember"
        "--remember-session"
        "--asterisks"
        "--sessions ${config.services.displayManager.sessionData.desktops}/share/wayland-sessions"
        "--cmd ${cfg.defaultSession}"
      ];
    };

    systemd.user.services.wallpaper = lib.mkIf (cfg.wallpaper != null) {
      description = "Wallpaper";
      wantedBy = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      after = [ "graphical-session.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.swaybg}/bin/swaybg -m fill -i ${cfg.wallpaper}";
        Restart = "on-failure";
      };
    };
  };
}
