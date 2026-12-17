args@{
  config,
  pkgs,
  lib,
  ...
}:
let
  ewm = args.osConfig.programs.ewm.enable or false;
  niri = pkgs.stdenv.hostPlatform.isLinux && !ewm;
in
{
  programs.waybar = lib.mkIf ewm {
    enable = true;
    systemd.enable = true;
    settings.mainBar = {
      layer = "top";
      position = "top";
      height = 42;
      spacing = 6;
      modules-left = [ "custom/host" "ext/workspaces" ];
      modules-center = [ "clock" ];
      modules-right = [ "custom/music" "cpu" "memory" "network" "wireplumber" "battery" ];

      "custom/host" = {
        format = "  ${args.osConfig.networking.hostName}";
        tooltip = false;
        on-click = "emacsclient -e '(ewm-overview-toggle)'";
      };
      "ext/workspaces" = {
        format = "{name}";
        on-click = "activate";
      };
      clock = {
        format = "  {:%a  %d %b    ·    %H:%M}";
        tooltip-format = "<tt>{calendar}</tt>";
      };
      # The current empv track, from Emacs. Emacs sends signal 8 when the
      # track or the player state changes. No output hides the module.
      "custom/music" = {
        exec = toString (pkgs.writeShellScript "waybar-music" ''
          ${config.programs.emacs.finalPackage}/bin/emacsclient \
            -e '(string-trim (or (my/empv-mode-line) ""))' 2>/dev/null \
            | ${pkgs.jq}/bin/jq -r . 2>/dev/null
        '');
        interval = "once";
        signal = 8;
        max-length = 50;
        tooltip = false;
      };
      cpu = {
        format = "  {usage}%";
        interval = 5;
      };
      memory.format = "  {used:0.1f}G";
      network = {
        format-wifi = "  {signalStrength}%";
        format-ethernet = "󰈀  LAN";
        format-disconnected = "󰖪  offline";
        tooltip-format = "{ifname}  {ipaddr}";
        tooltip-format-wifi = "{essid}  {ipaddr}";
      };
      wireplumber = {
        format = "  {volume}%";
        format-muted = "󰝟  mute";
        on-click = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
        scroll-step = 3;
      };
      battery = {
        format = "{icon}  {capacity}%";
        format-icons = [ "" "" "" "" "" ];
        format-charging = "  {capacity}%";
        states = { warning = 25; critical = 12; };
      };
    };
    style = ''
      * {
        font-family: "DejaVu Sans Mono", "Symbols Nerd Font Mono";
        font-size: 13px;
        font-weight: bold;
        min-height: 0;
        border: none;
      }
      window#waybar { background: transparent; color: #c0caf5; }
      window#waybar label { text-shadow: 0 1px 2px rgba(0, 0, 0, 0.45); }
      .modules-left { margin-left: 12px; }
      .modules-right { margin-right: 12px; }
      #custom-host, #custom-music, #workspaces, #clock, #cpu, #memory, #network, #wireplumber, #battery {
        margin: 5px 0;
        padding: 0 12px;
        background: rgba(36, 40, 59, 0.76);
        border-radius: 16px;
      }
      #workspaces { padding: 3px; }
      #workspaces button {
        min-width: 28px;
        padding: 0 4px;
        background: transparent;
        color: #a9b1d6;
        border-radius: 13px;
        box-shadow: none;
      }
      #custom-host, #workspaces button.active {
        background: rgba(187, 154, 247, 0.88);
        color: #151521;
      }
      #workspaces button:hover, #custom-host:hover {
        background: rgba(125, 207, 255, 0.9);
        color: #151521;
      }
      #clock { color: #c0caf5; padding: 0 18px; }
      #custom-music { color: #9ece6a; }
      #cpu { color: #ff9e64; }
      #memory { color: #bb9af7; }
      #network { color: #7dcfff; }
      #wireplumber { color: #7aa2f7; }
      #battery { color: #9ece6a; }
      #battery.warning { color: #e0af68; }
      #battery.critical, #network.disconnected, #wireplumber.muted { color: #f7768e; }
      tooltip { background: #24283b; color: #c0caf5; border-radius: 10px; }
    '';
  };

  xdg.configFile."waybar/config.jsonc" = lib.mkIf niri {
    text = ''
      {
          "layer": "top",
          "position": "top",
          "height": 30,
          "spacing": 0,

          "modules-left": [],
          "modules-center": ["clock"],
          "modules-right": ["pulseaudio", "memory", "battery", "temperature", "cpu"],

          "niri/workspaces": {
              "format": "{index}"
          },

          "clock": {
              "format": "{:%a %b %d %I:%M:%S %p}",
              "interval": 1,
              "tooltip-format": "<tt>{calendar}</tt>"
          },

          "cpu": {
              "format": " {usage}%",
              "interval": 2
          },

          "memory": {
              "format": " {used:0.1f}G",
              "tooltip-format": "{used:0.1f}G / {total:0.1f}G"
          },

          "temperature": {
              "format": " {temperatureC}°C",
              "critical-threshold": 80
          },

          "battery": {
              "states": {
                  "warning": 30,
                  "critical": 15
              },
              "format": "{icon} {capacity}%",
              "format-charging": "{icon} {capacity}%",
              "format-icons": ["", "", "", "", ""]
          },

          "pulseaudio": {
              "format": "{icon} {volume}%",
              "format-muted": " muted",
              "format-icons": {
                  "default": ["", "", ""]
              },
              "on-click": "pavucontrol",
              "on-scroll-up": "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+",
              "on-scroll-down": "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"
          }
      }
    '';
  };

  xdg.configFile."waybar/style.css" = lib.mkIf niri {
    text = ''
      * {
          font-family: monospace;
          font-size: 13px;
          min-height: 0;
      }

      window#waybar {
          background-color: rgba(0, 0, 0, 0.5);
          color: #ffffff;
      }

      #clock,
      #cpu,
      #memory,
      #temperature,
      #battery,
      #pulseaudio {
          padding: 0 10px;
          color: #ffffff;
      }

      #clock {
          background-color: transparent;
      }

      #battery.charging {
          color: #26a65b;
      }

      #battery.warning:not(.charging) {
          color: #f0ad4e;
      }

      #battery.critical:not(.charging) {
          color: #e74c3c;
      }

      #temperature.critical {
          color: #e74c3c;
      }
    '';
  };
}
