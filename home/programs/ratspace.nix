# ratspace, on NixOS hosts that offer it (hosts/common/desktops.nix). The
# system module adds the greeter session; this module writes the config.
#
# The config starts from upstream's config/ratspace.toml (every key is
# there, with comments) and overrides only what differs below. A table
# replaces upstream's whole `keys` list, so a binding list given here must be
# complete. The leader is Alt: Alt+n new pane, Alt+t new tab, Alt+Space the
# zoomable "space" of panes, Alt+Shift shows the bar.
args@{
  pkgs,
  lib,
  ...
}:
let
  enabled = args.osConfig.desktops.ratspace.enable or false;
  toml = pkgs.formats.toml { };
  upstream = builtins.fromTOML (builtins.readFile "${pkgs.ratspace.src}/config/ratspace.toml");
in
lib.mkIf enabled {
  xdg.configFile."ratspace/ratspace.toml".source = toml.generate "ratspace.toml" (
    lib.recursiveUpdate upstream {
      # Upstream's sizes suit a HiDPI screen; ratspace does no output
      # scaling, and thunk is 1080p. Alt+= / Alt+- change it live.
      font.size = 20.0;
      # The greeter session does not get XCURSOR_THEME from Home Manager, so
      # name the theme (home.pointerCursor in roles/desktop.nix installs it).
      pointer = {
        cursor_theme = "Adwaita";
        cursor_size = 24;
      };
      bar = {
        command = [ (lib.getExe pkgs.i3status) ];
        font_size = 16.0;
      };
      bindings = {
        leader = "alt";
        multiplexer = [
          {
            key = "Enter";
            action = "NewPane";
          }
        ];
      };
      compositor = {
        style = {
          border = "rounded";
        };
      };
    }
  );

  # The default font; ratspace falls back to the system monospace without it.
  home.packages = [ pkgs.nerd-fonts.jetbrains-mono ];

  # The bar speaks the i3bar protocol. i3status picks its output format from
  # its parent's name, which is not i3bar here, so set it.
  programs.i3status = {
    enable = true;
    general.output_format = "i3bar";
  };
}
