# Hyprland, on NixOS hosts that enable it (hosts/common/desktops.nix). The
# system module installs Hyprland and starts it through UWSM, so this module
# only writes the config. Alt is the main modifier.
#
# Hyprland 0.53+ reads Lua (hyprland.lua); the reference config and API stubs
# are in the package's share/hypr. Check a change with
#   Hyprland --verify-config -c ~/.config/hypr/hyprland.lua
args@{
  config,
  lib,
  pkgs,
  ...
}:
let
  enabled = args.osConfig.programs.hyprland.enable or false;
  # nushell comes with the workstation role; without it, foot runs the login shell.
  terminal =
    if config.programs.nushell.enable then
      "foot ${lib.getExe config.programs.nushell.package}"
    else
      "foot";
in
{
  # On PATH too, e.g. `hyprshutdown -p "systemctl poweroff"`.
  home.packages = lib.mkIf enabled [ pkgs.hyprshutdown ];
  xdg.configFile."hypr/hyprland.lua" = lib.mkIf enabled {
    text = ''
      hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

      -- Launch through UWSM so each app gets its own systemd scope.
      local function run(cmd)
        return hl.dsp.exec_cmd("uwsm app -- " .. cmd)
      end

      hl.config({
        input = {
          kb_options = "caps:swapescape,compose:ralt",
          numlock_by_default = true,
          -- Tap-to-click off: libinput 1.33's tap code aborts the compositor
          -- (assertion tp->tap.nfingers_down <= tp->nfingers_down) on edge palms.
          touchpad = { natural_scroll = true, tap_to_click = false },
        },
        general = {
          gaps_in = 8,
          gaps_out = 16,
          border_size = 3,
          col = {
            active_border = "rgb(7fc8ff)",
            inactive_border = "rgb(505050)",
          },
          layout = "dwindle",
        },
        -- No blur or shadows: each costs GPU time on every frame, and so
        -- battery on the laptop's integrated graphics.
        decoration = {
          rounding = 10,
          blur = { enabled = false },
          shadow = { enabled = false },
        },
        -- Windows and workspaces change at once, with no animations.
        animations = { enabled = false },
        dwindle = { preserve_split = true },
        misc = {
          force_default_wallpaper = 0,
          disable_hyprland_logo = true,
        },
      })

      hl.window_rule({
        name = "float-pip",
        match = { title = "^Picture-in-Picture$" },
        float = true,
      })

      -- The login shell stays zsh (ssh "a && b"), so the terminal asks for nu.
      hl.bind("ALT + Return", run("${terminal}"))
      -- Apps picked in rofi also get their own UWSM scope.
      hl.bind("SUPER + SPACE", run("rofi -show drun -run-command 'uwsm app -- {cmd}'"))
      hl.bind("ALT + B", run("surfer"))
      hl.bind("ALT + SHIFT + B", run("firefox"))
      hl.bind("SUPER + ALT + L", hl.dsp.exec_cmd("swaylock"))
      hl.bind("ALT + Q", hl.dsp.window.close())
      hl.bind("ALT + F", hl.dsp.window.fullscreen({ mode = "maximized" }))
      hl.bind("ALT + SHIFT + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
      hl.bind("SUPER + V", hl.dsp.window.float())
      hl.bind("SUPER + W", hl.dsp.group.toggle())
      -- Hyprland has no minimize, so a special workspace holds hidden
      -- windows. Alt+Shift+S hides the focused one (e.g. Mullvad VPN);
      -- Alt+S shows or hides them all over the current workspace.
      hl.bind("ALT + S", hl.dsp.workspace.toggle_special("hidden"))
      hl.bind("ALT + SHIFT + S", hl.dsp.window.move({ workspace = "special:hidden", follow = false }))
      -- Log out: hyprshutdown asks every app to close (so they can save),
      -- then exits Hyprland, which ends the UWSM session.
      hl.bind("SUPER + SHIFT + E", hl.dsp.exec_cmd("${lib.getExe pkgs.hyprshutdown}"))
      -- screencap is from hosts/common/desktops.nix. Screenshots go to
      -- ~/Pictures/Screenshots and the clipboard; recordings go to
      -- ~/Videos/Recordings, and the same key stops them.
      hl.bind("ALT + SHIFT + P", hl.dsp.exec_cmd("screencap shot region"))
      hl.bind("Print", hl.dsp.exec_cmd("screencap shot"))
      hl.bind("ALT + SHIFT + R", hl.dsp.exec_cmd("screencap rec"))
      hl.bind("CTRL + ALT + SHIFT + R", hl.dsp.exec_cmd("screencap rec region"))

      local directions = { H = "left", J = "down", K = "up", L = "right" }
      local arrows = { left = "left", down = "down", up = "up", right = "right" }
      for key, dir in pairs(directions) do
        hl.bind("SUPER + CTRL + " .. key, hl.dsp.window.move({ direction = dir }))
      end
      for key, dir in pairs(arrows) do
        hl.bind("SUPER + " .. key, hl.dsp.focus({ direction = dir }))
      end
      hl.bind("ALT + H", hl.dsp.focus({ direction = "left" }))
      hl.bind("ALT + J", hl.dsp.focus({ direction = "down" }))
      hl.bind("ALT + K", hl.dsp.focus({ direction = "up" }))
      hl.bind("ALT + L", hl.dsp.focus({ direction = "right" }))

      hl.bind("ALT + SHIFT + J", hl.dsp.focus({ workspace = "e-1" }))
      hl.bind("ALT + SHIFT + L", hl.dsp.focus({ workspace = "e+1" }))
      hl.bind("SUPER + H", hl.dsp.focus({ workspace = "e-1" }))
      hl.bind("SUPER + L", hl.dsp.focus({ workspace = "e+1" }))
      hl.bind("SUPER + SHIFT + J", hl.dsp.window.move({ workspace = "e+1" }))
      hl.bind("SUPER + SHIFT + K", hl.dsp.window.move({ workspace = "e-1" }))
      for i = 1, 9 do
        hl.bind("SUPER + " .. i, hl.dsp.focus({ workspace = i }))
        hl.bind("SUPER + CTRL + " .. i, hl.dsp.window.move({ workspace = i }))
        -- Send the window there and stay on the current workspace.
        hl.bind("ALT + SHIFT + " .. i, hl.dsp.window.move({ workspace = i, follow = false }))
      end

      local grow = { repeating = true }
      hl.bind("SUPER + minus", hl.dsp.window.resize({ x = -40, y = 0, relative = true }), grow)
      hl.bind("SUPER + equal", hl.dsp.window.resize({ x = 40, y = 0, relative = true }), grow)
      hl.bind("SUPER + SHIFT + minus", hl.dsp.window.resize({ x = 0, y = -40, relative = true }), grow)
      hl.bind("SUPER + SHIFT + equal", hl.dsp.window.resize({ x = 0, y = 40, relative = true }), grow)

      hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
      hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

      local held = { locked = true, repeating = true }
      hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1+ -l 1.0"), held)
      hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1-"), held)
      hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl --class=backlight set +10%"), held)
      hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl --class=backlight set 10%-"), held)

      local locked = { locked = true }
      hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), locked)
      hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), locked)
      hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), locked)
      hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), locked)
      hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), locked)
    '';
  };
}
