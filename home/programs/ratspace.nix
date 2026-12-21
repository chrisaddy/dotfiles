# ratspace, on NixOS hosts that offer it (hosts/common/desktops.nix). The
# system module adds the greeter session; this module writes the config.
#
# The config starts from upstream's config/ratspace.toml (every key is
# there, with comments) and overrides only what differs below. A table
# replaces upstream's whole `keys` list, so a binding list given here must be
# complete. The leader is Alt: Alt+n new pane, Alt+t new tab, Alt+Space the
# zoomable "space" of panes, Alt+Shift shows the bar.
#
# pkgs/ratspace adds an `Exec` action, which runs a program in the background;
# its windows open in the active pane. In multiplexer.keys:
#   { key = "o"; action = "Exec"; command = [ "foot" ]; }
# A command is a program and its arguments, not a shell line: use
# [ "sh" "-c" "..." ] for pipes or `~`.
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
      env = {

        TERM = "xterm-256color";
      };

      # Upstream's sizes suit a HiDPI screen; ratspace does no output
      # scaling, and thunk is 1080p. Alt+= / Alt+- change it live.
      font.size = 20.0;
      # The greeter session does not get XCURSOR_THEME from Home Manager, so
      # name the theme (home.pointerCursor in roles/desktop.nix installs it).

      keyboard = {

        repeat_delay = 180;
        repeat_rate = 80;
      };
      pointer = {
        cursor_theme = "Adwaita";
        cursor_size = 24;
        touchpad_acceleration = 0.3;
        mouse_acceleration = 0.0;
      };
      bar = {
        command = [ (lib.getExe pkgs.i3status) ];
        font_size = 16.0;
      };
      bindings = {
        leader = "alt";
        space.keys = [
          {
            key = "0";
            action = "ResetView";
          }
          {
            key = "f";
            action = "ToggleFullscreen";
          }
          {
            key = "Left";
            action = "PanLeft";
          }
          {
            key = "Right";
            action = "PanRight";
          }
          {
            key = "Up";
            action = "PanUp";
          }
          {
            key = "Down";
            action = "PanDown";
          }
          {
            key = "=";
            action = "ZoomIn";
          }
          {
            key = "-";
            action = "ZoomOut";
          }
          # {
          #   key = "h";
          #   with = "shift";
          #   action = "MoveLeft";
          # }
          # { key = "l"; with = "shift"; action = "MoveRight"; }
          # { key = "k"; with = "shift"; action = "MoveUp"; }
          # { key = "j"; with = "shift"; action = "MoveDown"; }
        ];
        resize.keys = [
          {
            key = "Escape";
            action = "ExitResize";
          }
          {
            key = "Enter";
            action = "ExitResize";
          }
          {
            key = "h";
            action = "ResizeLeft";
          }
          {
            key = "l";
            action = "ResizeRight";
          }
          {
            key = "k";
            action = "ResizeUp";
          }
          {
            key = "j";
            action = "ResizeDown";
          }
          {
            key = "Left";
            action = "ResizeLeft";
          }
          {
            key = "Right";
            action = "ResizeRight";
          }
          {
            key = "Up";
            action = "ResizeUp";
          }
          {
            key = "Down";
            action = "ResizeDown";
          }
        ];
        multiplexer.keys = [
          {

            key = "o";
            action = "Exec";
            command = [ "rofi -show drun" ];
          }
          {
            key = "Enter";
            action = "NewPane";
          }
          {
            key = "Shift";
            action = "ShowBar";
          }
          {
            key = "n";
            action = "NewPane";
          }
          {
            key = "q";
            action = "ClosePane";
          }
          {
            key = "w";
            action = "CloseWindow";
          }
          {
            key = "t";
            action = "NewTab";
          }
          {
            key = "x";
            action = "CloseTab";
          }
          {
            key = "]";
            action = "NextTab";
          }
          {
            key = "[";
            action = "PreviousTab";
          }
          {
            key = "\\";
            action = "CycleLayout";
          }
          {
            key = "f";
            action = "ToggleFloatingPane";
          }
          {
            key = "h";
            action = "FocusPreviousPane";
          }
          {
            key = "l";
            action = "FocusNextPane";
          }
          # {
          #   key = "Enter";
          #   action = "ToggleTerminalFocus";
          # }
          {
            key = "=";
            action = "IncreaseFontSize";
          }
          {
            key = "-";
            action = "DecreaseFontSize";
          }
          {
            key = "0";
            action = "ResetFontSize";
          }
          {
            key = "Space";
            action = "ToggleSpace";
          }
          {
            key = "r";
            action = "ResizeMode";
          }
          {
            key = "1";
            action = "Tab1";
          }
          {
            key = "2";
            action = "Tab2";
          }
          {
            key = "3";
            action = "Tab3";
          }
          {
            key = "4";
            action = "Tab4";
          }
          {
            key = "5";
            action = "Tab5";
          }
          {
            key = "6";
            action = "Tab6";
          }
          {
            key = "7";
            action = "Tab7";
          }
          {
            key = "8";
            action = "Tab8";
          }
          {
            key = "9";
            action = "Tab9";
          }
        ];
      };
      compositor = {
        style = {
          border = "rounded";
          active_border_color = "#74879a";
          inactive_border_color = "#465363";
        };
        theme = {
          foreground = "#d6deeb";
          background = "#111827";
          ui = {
            text = "#cbd5e1";
            muted = "#8a9aaa";
            active = "#27384d";
            selected = "#273344";
            inactive = "#1b2534";
          };
          space = {
            background = "#111827";
            star_dim = "#39485b";
            star_medium = "#58697e";
            star_bright = "#8292a5";
            twinkle_strength = 64; # set to 0 to disable
            twinkle_interval_ms = 150; # set to 0 to disable
          };
          normal = {
            black = "#011627";
            red = "#ef5350";
            green = "#addb67";
            yellow = "#ecc48d";
            blue = "#82aaff";
            magenta = "#c792ea";
            cyan = "#7fdbca";
            white = "#d6deeb";
          };
          bright = {
            black = "#64748b";
            red = "#ff6b6b";
            green = "#c5e478";
            yellow = "#f2d49f";
            blue = "#a3bcff";
            magenta = "#d6adf5";
            cyan = "#a1e8db";
            white = "#ffffff";
          };
        };
      };
    }
  );

  # The default font; ratspace falls back to the system monospace without it.
  home.packages = [ pkgs.nerd-fonts.jetbrains-mono ];

  # The bar speaks the i3bar protocol. i3status picks its output format from
  # its parent's name, which is not i3bar here, so set it.
  # programs.i3status = {
  #   enable = true;
  #   general.output_format = "i3bar";
  # };
}
