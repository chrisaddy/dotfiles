{
  config,
  pkgs,
  lib,
  ...
}:
let
  workspaces = map toString (lib.range 1 9);
  forWorkspaces = f: lib.listToAttrs (map f workspaces);
in
{
  # AeroSpace tiling window manager — macOS counterpart of niri. Started by a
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
        outer.top = 8;
        outer.right = 8;
      };

      # Only workspaces 1-9, as in niri: binding alt-<letter> globally would
      # also swallow macOS's option-key characters (alt-e, alt-u, …).
      mode.main.binding = {
        alt-enter = "exec-and-forget open -na ${config.programs.wezterm.package}/Applications/WezTerm.app";

        alt-slash = "layout tiles horizontal vertical";
        alt-comma = "layout accordion horizontal vertical";

        alt-h = "focus left";
        alt-j = "focus down";
        alt-k = "focus up";
        alt-l = "focus right";

        alt-shift-h = "move left";
        alt-shift-j = "move down";
        alt-shift-k = "move up";
        alt-shift-l = "move right";

        alt-minus = "resize smart -50";
        alt-equal = "resize smart +50";

        alt-tab = "workspace-back-and-forth";
        alt-shift-tab = "move-workspace-to-monitor --wrap-around next";

        alt-shift-semicolon = "mode service";
      }
      // forWorkspaces (ws: lib.nameValuePair "alt-${ws}" "workspace ${ws}")
      // forWorkspaces (ws: lib.nameValuePair "alt-shift-${ws}" "move-node-to-workspace ${ws}");

      mode.service.binding = {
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
