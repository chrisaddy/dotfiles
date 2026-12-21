# Wayland sessions for a NixOS desktop: ratspace and Hyprland, plus any other
# session a host enables. greetd/tuigreet on tty1 lists every
# installed session; F3 picks one and --remember-session keeps the choice.
#
# The Home Manager side (hyprland.nix, waybar.nix, ratspace.nix)
# reads osConfig, so importing this module is all a host needs. ratspace
# comes from the flake's overlay (pkgs/ratspace), which the host must apply.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.desktops;

  # ratspace has no session file or xkb settings of its own: it runs on the VT
  # through libseat/logind, and xkbcommon reads the layout from XKB_DEFAULT_*.
  #
  # It does not tell systemd it has started either. So this script waits for
  # its Wayland socket, hands WAYLAND_DISPLAY to the user manager and starts
  # ratspace-session.target, which pulls in graphical-session.target and with
  # it waybar and the wallpaper, as UWSM does for Hyprland. ratspace only gives
  # WAYLAND_DISPLAY to its own panes.
  ratspaceSession =
    let
      start = pkgs.writeShellScriptBin "ratspace-session" ''
        export XDG_CURRENT_DESKTOP=ratspace XDG_SESSION_DESKTOP=ratspace XDG_SESSION_TYPE=wayland
        export XKB_DEFAULT_LAYOUT=${lib.escapeShellArg config.services.xserver.xkb.layout}
        export XKB_DEFAULT_OPTIONS=${lib.escapeShellArg config.services.xserver.xkb.options}
        unset WAYLAND_DISPLAY
        PATH=${lib.makeBinPath [ pkgs.coreutils pkgs.findutils config.systemd.package ]}:$PATH

        runtime=''${XDG_RUNTIME_DIR:?}
        marker=$(mktemp "$runtime/ratspace-start.XXXXXX")
        ${lib.getExe pkgs.ratspace} --tty &
        ratspace=$!

        # A crashed session can leave a stale wayland-N behind, which ratspace
        # then binds again, so look for a socket created after the marker.
        for _ in $(seq 100); do
          kill -0 "$ratspace" 2>/dev/null || break
          socket=$(find "$runtime" -maxdepth 1 -name 'wayland-*' -type s -newer "$marker" -print -quit)
          [ -n "$socket" ] && break
          sleep 0.1
        done
        rm -f "$marker"

        if [ -n "''${socket:-}" ]; then
          export WAYLAND_DISPLAY=''${socket##*/}
          systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE
          systemctl --user start --no-block ratspace-session.target
        fi

        wait "$ratspace"
        status=$?
        systemctl --user stop ratspace-session.target graphical-session.target
        systemctl --user unset-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP
        exit "$status"
      '';
    in
    (pkgs.writeTextDir "share/wayland-sessions/ratspace.desktop" ''
      [Desktop Entry]
      Name=ratspace
      Comment=Terminal-first desktop with a built-in multiplexer
      Exec=/run/current-system/sw/bin/ratspace-session
      Type=Application
      DesktopNames=ratspace
    '')
    // {
      providedSessions = [ "ratspace" ];
      # The greeter keeps the session list it started with until greetd
      # restarts, so Exec names the stable profile path: a switch then reaches
      # the next login without a reboot.
      inherit start;
    };

  # gpu-screen-recorder captures from the GPU (KMS), so it works in every
  # session, ratspace included, which has no wlr-screencopy for grim or
  # wf-recorder. This is the same build the programs.gpu-screen-recorder
  # module installs: it finds the setcap gsr-kms-server in the wrapper dir,
  # which saves a password prompt per capture.
  gsr = pkgs.gpu-screen-recorder.override { inherit (config.security) wrapperDir; };
  screencap = pkgs.writeShellApplication {
    name = "screencap";
    runtimeInputs = [
      gsr
      pkgs.slurp
      pkgs.wl-clipboard
      pkgs.procps
      pkgs.coreutils
    ];
    text = ''
      usage() {
        cat <<'EOF'
      usage: screencap shot [region]   PNG to ~/Pictures/Screenshots, also copied to the clipboard
             screencap rec [region]    record to ~/Videos/Recordings (with system audio);
                                       run it again, or screencap stop, to stop and save
             screencap stop
      region asks for an area with slurp (Hyprland; not ratspace).
      EOF
      }

      state="''${XDG_RUNTIME_DIR:-/tmp}/screencap"
      stamp=$(date +%Y-%m-%d_%H-%M-%S)

      # Whole first monitor, or an area picked with slurp (Esc cancels).
      target() {
        if [ "''${1:-}" = region ]; then
          area=$(slurp -f '%wx%h+%x+%y') || exit 1
          capture=(-w region -region "$area")
        else
          capture=(-w screen)
        fi
      }

      # Waybar's custom/recording module (signal 9) shows a running recording.
      bar() { pkill -RTMIN+9 -x waybar || true; }

      recording() { [ -f "$state.pid" ] && kill -0 "$(head -n1 "$state.pid")" 2>/dev/null; }

      stop() {
        recording || { echo "screencap: not recording" >&2; return 1; }
        pid=$(head -n1 "$state.pid")
        file=$(sed -n 2p "$state.pid")
        # SIGINT makes gpu-screen-recorder finish and save the file.
        kill -INT "$pid"
        while kill -0 "$pid" 2>/dev/null; do sleep 0.2; done
        rm -f "$state.pid"
        bar
        echo "$file"
      }

      case "''${1:-}" in
        shot)
          target "''${2:-}"
          dir="''${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
          mkdir -p "$dir"
          file="$dir/$stamp.png"
          gpu-screen-recorder "''${capture[@]}" -o "$file" >/dev/null
          wl-copy --type image/png <"$file" || true
          echo "$file"
          ;;
        rec)
          if recording; then stop; exit; fi
          target "''${2:-}"
          dir="''${XDG_VIDEOS_DIR:-$HOME/Videos}/Recordings"
          mkdir -p "$dir"
          file="$dir/$stamp.mp4"
          gpu-screen-recorder "''${capture[@]}" -f 60 -a default_output -o "$file" \
            >/dev/null 2>"$state.log" &
          printf '%s\n%s\n' "$!" "$file" >"$state.pid"
          disown
          sleep 0.5
          if ! recording; then
            rm -f "$state.pid"
            echo "screencap: gpu-screen-recorder failed; see $state.log" >&2
            exit 1
          fi
          bar
          echo "recording to $file"
          ;;
        stop) stop ;;
        -h | --help | help) usage ;;
        *) usage >&2; exit 2 ;;
      esac
    '';
  };
in
{
  options.desktops = {
    defaultSession = lib.mkOption {
      type = lib.types.str;
      # ratspace when it is on, else Hyprland through UWSM.
      default =
        if cfg.ratspace.enable then
          "/run/current-system/sw/bin/ratspace-session"
        else
          "uwsm start hyprland-uwsm.desktop";
      defaultText = lib.literalExpression ''"/run/current-system/sw/bin/ratspace-session"'';
      example = "uwsm start hyprland-uwsm.desktop";
      description = "Command tuigreet runs before a session has been remembered.";
    };
    wallpaper = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Image swaybg draws in every session.";
    };
    ratspace.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Offer ratspace in the greeter. Needs pkgs.ratspace from the flake's overlay.";
    };
  };

  config = {
    programs.hyprland = {
      enable = true;
      # Pick "Hyprland (uwsm-managed)" in the greeter. Plain "Hyprland" never
      # reaches graphical-session.target, so waybar and the wallpaper stay off.
      withUWSM = true;
    };

    # Launcher, locker, screenshots and media keys for the Hyprland binds.
    environment.systemPackages = with pkgs; [
      rofi
      swaylock
      playerctl
      grim
      slurp
      brightnessctl
      wl-clipboard
      screencap
    ]
    ++ lib.optional cfg.ratspace.enable ratspaceSession.start;
    security.pam.services.swaylock = { };

    # Screenshots and screen recording: `screencap` (above), bound to keys in
    # hyprland.nix. In ratspace, run it from a pane.
    programs.gpu-screen-recorder.enable = true;

    # Lists ratspace in the greeter's sessions next to Hyprland.
    services.displayManager.sessionPackages = lib.mkIf cfg.ratspace.enable [ ratspaceSession ];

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

    # Started by the ratspace session script once ratspace has a socket.
    systemd.user.targets.ratspace-session = lib.mkIf cfg.ratspace.enable {
      description = "ratspace session";
      bindsTo = [ "graphical-session.target" ];
      wants = [ "graphical-session-pre.target" ];
      after = [ "graphical-session-pre.target" ];
      before = [ "graphical-session.target" ];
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
