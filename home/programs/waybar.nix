args@{
  config,
  pkgs,
  lib,
  ...
}:
let
  os = args.osConfig or { };
  enabled = name: os.programs.${name}.enable or false;
  # NixOS sessions (hosts/common/desktops.nix) share one
  # systemd-started bar; a standalone Linux Home Manager gets the plain niri
  # config at the bottom.
  managed = lib.any enabled [ "niri" "hyprland" ];
  niri = pkgs.stdenv.hostPlatform.isLinux && !managed;

  # Mullvad's tunnel state, on hosts that run its daemon. `status listen`
  # prints one JSON line per state change, so the module updates at once
  # with no polling; the loop survives a daemon restart.
  mullvad = os.services.mullvad-vpn.enable or false;
  mullvadCli = "${os.services.mullvad-vpn.package}/bin/mullvad";
  vpnStatus = pkgs.writeShellScript "waybar-vpn" ''
    while true; do
      ${mullvadCli} status --json listen 2>/dev/null \
        | ${pkgs.jq}/bin/jq --unbuffered -c '
            (.details.location // {}) as $loc
            | ([$loc.city, $loc.country] | map(select(.)) | join(", ")) as $place
            | if .state == "connected" then
                { text: "  \($loc.country // "connected")",
                  class: "connected",
                  tooltip: "Mullvad: \($place)\n\($loc.hostname // "")  \($loc.ipv4 // "")" }
              elif .state == "connecting" or .state == "disconnecting" then
                { text: "  \(.state)…", class: "connecting",
                  tooltip: "Mullvad: \(.state)" }
              elif .state == "error" then
                { text: "  blocked", class: "error",
                  tooltip: "Mullvad: error, traffic blocked" }
              else
                { text: "  off", class: "disconnected",
                  tooltip: "Mullvad: disconnected\nVisible location: \($place)" }
              end'
      echo '{"text":"  no daemon","class":"error","tooltip":"mullvad-daemon is not reachable"}'
      sleep 3
    done
  '';
  vpnToggle = pkgs.writeShellScript "waybar-vpn-toggle" ''
    if ${mullvadCli} status --json | ${pkgs.jq}/bin/jq -e '.state == "disconnected"' >/dev/null; then
      exec ${mullvadCli} connect
    else
      exec ${mullvadCli} disconnect
    fi
  '';

  # The bar differs between sessions only in its workspaces module and what
  # clicking the host name does.
  sessions = {
    niri = {
      module = "niri/workspaces";
      settings.format = "{index}";
      hostClick = "niri msg action toggle-overview";
    };
    hyprland = {
      module = "hyprland/workspaces";
      settings.format = "{name}";
      hostClick = "hyprctl dispatch workspace previous";
    };
    # ratspace has no workspace protocol for waybar; its tabs are its own.
    ratspace = {
      module = null;
      settings = { };
      hostClick = null;
    };
  };
  barFor = s: mainBar // {
    modules-left = [ "custom/host" ] ++ lib.optional (s.module != null) s.module;
    "custom/host" = mainBar."custom/host" // lib.optionalAttrs (s.hostClick != null) { on-click = s.hostClick; };
  } // lib.optionalAttrs (s.module != null) { ${s.module} = s.settings; };

  # A stale HYPRLAND_INSTANCE_SIGNATURE can linger in the user manager from an
  # earlier session, so test for a live socket. The ratspace session sets
  # XDG_CURRENT_DESKTOP and unsets it on exit. Anything else is niri.
  waybarSession = pkgs.writeShellScript "waybar-session" ''
    hypr="''${XDG_RUNTIME_DIR:-}/hypr/''${HYPRLAND_INSTANCE_SIGNATURE:-none}/.socket.sock"
    if [ -S "$hypr" ]; then session=hyprland
    elif [ "''${XDG_CURRENT_DESKTOP:-}" = ratspace ]; then session=ratspace
    else session=niri
    fi
    exec ${config.programs.waybar.package}/bin/waybar \
      -c "${config.xdg.configHome}/waybar/$session.json"
  '';

  mainBar = {
    layer = "top";
    position = "top";
    height = 42;
    spacing = 6;
    modules-center = [ "clock" ];
    modules-right = [ "custom/recording" "custom/music" "cpu" "memory" ]
      ++ lib.optional mullvad "custom/vpn"
      ++ [ "network" "wireplumber" "battery" ];

    "custom/host" = {
      format = "  ${args.osConfig.networking.hostName}";
      tooltip = false;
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
    # A running screencap recording (hosts/common/desktops.nix), which sends
    # signal 9 when one starts or stops. No output hides it; click to stop.
    "custom/recording" = {
      exec = toString (pkgs.writeShellScript "waybar-recording" ''
        pid="''${XDG_RUNTIME_DIR:-/tmp}/screencap.pid"
        if [ -f "$pid" ] && kill -0 "$(head -n1 "$pid")" 2>/dev/null; then
          echo "●  REC"
        fi
      '');
      interval = "once";
      signal = 9;
      on-click = "screencap stop";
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
  } // lib.optionalAttrs mullvad {
    # Click to connect or disconnect.
    "custom/vpn" = {
      exec = toString vpnStatus;
      return-type = "json";
      on-click = toString vpnToggle;
    };
  };
in
{
  xdg.configFile."waybar/niri.json" = lib.mkIf managed { text = builtins.toJSON (barFor sessions.niri); };
  xdg.configFile."waybar/hyprland.json" = lib.mkIf managed { text = builtins.toJSON (barFor sessions.hyprland); };
  xdg.configFile."waybar/ratspace.json" = lib.mkIf managed { text = builtins.toJSON (barFor sessions.ratspace); };

  systemd.user.services.waybar.Service.ExecStart = lib.mkIf managed (lib.mkForce "${waybarSession}");

  programs.waybar = lib.mkIf managed {
    enable = true;
    systemd.enable = true;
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
      #custom-host, #custom-music, #custom-recording, #custom-vpn, #workspaces, #clock, #cpu, #memory, #network, #wireplumber, #battery {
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
      #custom-recording { color: #f7768e; }
      #cpu { color: #ff9e64; }
      #memory { color: #bb9af7; }
      #network { color: #7dcfff; }
      #wireplumber { color: #7aa2f7; }
      #battery { color: #9ece6a; }
      #custom-vpn.connected { color: #9ece6a; }
      #custom-vpn.connecting { color: #e0af68; }
      #custom-vpn.disconnected, #custom-vpn.error { color: #f7768e; }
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
