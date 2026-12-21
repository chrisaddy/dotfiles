{
  config,
  pkgs,
  lib,
  ...
}:
let
  workspaces = map toString (lib.range 1 9);
  forWorkspaces = f: lib.listToAttrs (map f workspaces);

  # dmenu-style app launcher: list every .app bundle, pick one with `choose`
  # (a native dmenu clone), then open it. AeroSpace runs commands with a
  # minimal PATH, so the binding uses this script's store path.
  dmenuRun = pkgs.writeShellApplication {
    name = "dmenu_run";
    runtimeInputs = with pkgs; [
      choose-gui
      coreutils
      findutils
      gnused
    ];
    text = ''
      sel=$(
        find /Applications /System/Applications /System/Applications/Utilities \
          "$HOME/Applications" -maxdepth 2 -name '*.app' 2>/dev/null \
          | sed 's|.*/||; s|\.app$||' | sort -u | choose
      ) || exit 0
      [ -n "$sel" ] && /usr/bin/open -a "$sel"
    '';
  };
in
{
  # AeroSpace tiling window manager — macOS counterpart of Hyprland. Started by a
  # Home Manager launchd agent rather than its own start-at-login, which the
  # module forces off. Needs Accessibility permission on first launch.
  programs.aerospace = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    enable = true;
    launchd.enable = true;
    settings = {
      config-version = 2;
      enable-normalization-flatten-containers = true;
      enable-normalization-opposite-orientation-for-nested-containers = true;
      accordion-padding = 30;
      default-root-container-layout = "tiles";
      default-root-container-orientation = "auto";
      on-focused-monitor-changed = [ "move-mouse monitor-lazy-center" ];
      persistent-workspaces = workspaces;
      key-mapping.preset = "qwerty";

      gaps = {
        inner.horizontal = 8;
        inner.vertical = 8;
        outer.left = 8;
        outer.bottom = 8;
        # sketchybar.nix raises this to make room for the bar.
        outer.top = 8;
        outer.right = 8;
      };

      # Workspaces use cmd-1..9 (this takes tab switching from apps). Focus
      # and move stay on alt-h/j/k/l, because Rex uses cmd-h/j/k/l. Layout
      # and resize live in service mode, so cmd-slash, cmd-comma, cmd-minus,
      # cmd-equal and cmd-enter stay with the apps. Tab stays on alt,
      # because the Dock owns cmd-tab.
      mode.main.binding = {
        # darwin/default.nix turns off the Spotlight shortcut that owns cmd-space.
        cmd-space = "exec-and-forget ${dmenuRun}/bin/dmenu_run";

        alt-h = "focus left";
        alt-j = "focus down";
        alt-k = "focus up";
        alt-l = "focus right";

        alt-shift-h = "move left";
        alt-shift-j = "move down";
        alt-shift-k = "move up";
        alt-shift-l = "move right";

        alt-tab = "workspace-back-and-forth";
        alt-shift-tab = "move-workspace-to-monitor --wrap-around next";

        cmd-shift-semicolon = "mode service";
      }
      // forWorkspaces (ws: lib.nameValuePair "cmd-${ws}" "workspace ${ws}")
      // forWorkspaces (ws: lib.nameValuePair "cmd-shift-${ws}" "move-node-to-workspace ${ws}");

      # Layout keys apply once and go back to main. Resize keys stay in
      # service mode, so they repeat; esc goes back to main.
      mode.service.binding = {
        slash = [
          "layout tiles horizontal vertical"
          "mode main"
        ];
        comma = [
          "layout accordion horizontal vertical"
          "mode main"
        ];
        minus = "resize smart -50";
        equal = "resize smart +50";
        esc = [
          "reload-config"
          "mode main"
        ];
        r = [
          "flatten-workspace-tree"
          "mode main"
        ];
        f = [
          "layout floating tiling"
          "mode main"
        ];
        backspace = [
          "close-all-windows-but-current"
          "mode main"
        ];
        alt-shift-h = [
          "join-with left"
          "mode main"
        ];
        alt-shift-j = [
          "join-with down"
          "mode main"
        ];
        alt-shift-k = [
          "join-with up"
          "mode main"
        ];
        alt-shift-l = [
          "join-with right"
          "mode main"
        ];
      };
    };
  };
}
