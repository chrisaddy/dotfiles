{
  config,
  pkgs,
  lib,
  ...
}:
# SketchyBar status bar, the macOS counterpart of waybar. The look is a port
# of FelixKratz's config from January 2023 (github.com/FelixKratz/dotfiles,
# commit 71cd534). Workspaces come from AeroSpace instead of yabai.
#
# The fonts SF Pro and SF Symbols come from Homebrew casks in
# darwin/default.nix. Home Manager starts the bar with a launchd agent.
let
  aerospace = lib.getExe config.programs.aerospace.package;
  sketchybar = lib.getExe config.programs.sketchybar.finalPackage;
  jq = lib.getExe pkgs.jq;
  gh = lib.getExe pkgs.gh;
  switchAudio = lib.getExe' pkgs.switchaudio-osx "SwitchAudioSource";
  appFont = pkgs.sketchybar-app-font;

  workspaces = map toString (lib.range 1 9);

  font = "SF Pro";
  nerdFont = "JetBrainsMono Nerd Font";

  # Catppuccin Macchiato, as in the original config.
  col = {
    black = "0xff181926";
    white = "0xffcad3f5";
    red = "0xffed8796";
    green = "0xffa6da95";
    blue = "0xff8aadf4";
    yellow = "0xffeed49f";
    orange = "0xfff5a97f";
    magenta = "0xffc6a0f6";
    grey = "0xff939ab7";
    transparent = "0x00000000";
    bar = "0xcc24273a";
    bg1 = "0xff3c3e4f";
    bg2 = "0xff494d64";
  };

  # Felix's C helper. It reads the CPU load from the kernel and pushes it to
  # the graph items. It is much cheaper than a shell script every 2 seconds.
  cpuHelper = pkgs.stdenv.mkDerivation {
    pname = "sketchybar-cpu-helper";
    version = "0-unstable-2023-01-07";
    src = pkgs.fetchFromGitHub {
      owner = "FelixKratz";
      repo = "dotfiles";
      rev = "71cd5349e3da85bf93250a23ce443af5fad5a7ef";
      sparseCheckout = [ ".config/sketchybar/helper" ];
      hash = "sha256-Q8iAEk2qBoaACjzHYjPSmxDjrfucrCRNbNzgdlN/rYI=";
    };
    sourceRoot = "source/.config/sketchybar/helper";
    buildPhase = ''
      $CC -std=c99 -O3 helper.c -o sketchybar-cpu-helper
    '';
    installPhase = ''
      install -Dm755 sketchybar-cpu-helper $out/bin/sketchybar-cpu-helper
    '';
  };
  helperName = "git.felix.helper";

  # Updates all workspace items in one pass. A workspace shows when it is
  # focused or has windows. The focused one has a red number and hides its
  # app icons. The others show their app icons in a pill.
  spacesPlugin = pkgs.writeShellScript "sketchybar-spaces" ''
    source ${appFont}/bin/icon_map.sh

    focused="''${FOCUSED_WORKSPACE:-$(${aerospace} list-workspaces --focused)}"
    args=()
    for ws in ${lib.concatStringsSep " " workspaces}; do
      strip=" "
      while IFS= read -r app; do
        [ -n "$app" ] || continue
        __icon_map "$app"
        strip+=" $icon_result"
      done < <(${aerospace} list-windows --workspace "$ws" --format '%{app-name}' | sort -u)

      if [ "$ws" = "$focused" ]; then
        args+=(--set "space.$ws" drawing=on icon.highlight=on label.width=0)
      elif [ "$strip" != " " ]; then
        args+=(--set "space.$ws" drawing=on icon.highlight=off label.width=dynamic)
      else
        args+=(--set "space.$ws" drawing=off)
      fi

      if [ "$strip" != " " ]; then
        args+=(--set "space.$ws" label="$strip" label.drawing=on)
      else
        args+=(--set "space.$ws" label.drawing=off)
      fi
    done
    sketchybar --animate tanh 20 "''${args[@]}"
  '';

  # The layout of the focused window: tiles, accordion or floating. A click
  # toggles floating.
  layoutPlugin = pkgs.writeShellScript "sketchybar-layout" ''
    if [ "$SENDER" = "mouse.clicked" ]; then
      ${aerospace} layout floating tiling
    fi

    layout="$(${aerospace} list-windows --focused --format '%{window-layout}' 2>/dev/null)"
    case "$layout" in
      *accordion) sketchybar --set "$NAME" icon=􀏭 icon.color=${col.red} ;;
      floating) sketchybar --set "$NAME" icon=􀢌 icon.color=${col.magenta} ;;
      *) sketchybar --set "$NAME" icon=􀧍 icon.color=${col.orange} ;;
    esac
  '';

  calendarPlugin = pkgs.writeShellScript "sketchybar-calendar" ''
    sketchybar --set "$NAME" icon="$(date '+%a %d. %b')" label="$(date '+%H:%M')"
  '';

  brewPlugin = pkgs.writeShellScript "sketchybar-brew" ''
    count="$(HOMEBREW_NO_AUTO_UPDATE=1 /opt/homebrew/bin/brew outdated | wc -l | tr -d ' ')"

    color=${col.red}
    case "$count" in
      [3-5][0-9]) color=${col.orange} ;;
      [1-2][0-9]) color=${col.yellow} ;;
      [1-9]) color=${col.white} ;;
      0) color=${col.green}; count=􀆅 ;;
    esac

    sketchybar --set "$NAME" label="$count" icon.color="$color"
  '';

  # GitHub notifications: a count on the bell, and a popup with one row for
  # each notification. A click on a row opens it in the browser.
  githubPlugin = pkgs.writeShellScript "sketchybar-github" ''
    update() {
      notifications="$(${gh} api notifications)" || exit 0
      count="$(${jq} 'length' <<<"$notifications")"

      args=()
      if [ "$count" = "0" ]; then
        args+=(--set "$NAME" icon=􀋚 label=0)
      else
        args+=(--set "$NAME" icon=􀝗 label="$count")
      fi

      prev="$(sketchybar --query github.bell | ${jq} -r .label.value)"
      args+=(--remove '/github.notification\..*/' --set github.bell icon.color=${col.blue})

      n=0
      while IFS=$'\t' read -r repo api type title; do
        [ -n "$title" ] || continue
        n=$((n + 1))
        url="https://github.com/notifications"
        case "$type" in
          Issue) color=${col.green}; icon=􀍷 ;;
          PullRequest) color=${col.magenta}; icon=􀙡 ;;
          Commit) color=${col.white}; icon=􀡚 ;;
          *) color=${col.white}; icon=􀒤 ;;
        esac
        if [ -n "$api" ]; then
          url="$(${gh} api "$api" --jq .html_url 2>/dev/null || echo "$url")"
        fi
        if grep -Eiq 'deprecat|break|broke' <<<"$title"; then
          color=${col.red}
          icon=􀁞
          args+=(--set github.bell icon.color=${col.red})
        fi
        args+=(--clone "github.notification.$n" github.template
          --set "github.notification.$n"
            label="$title"
            icon="$icon $repo:"
            icon.color="$color"
            icon.background.color="$color"
            position=popup.github.bell
            drawing=on
            click_script="open '$url'; sketchybar --set github.bell popup.drawing=off")
      done < <(${jq} -r '.[] | [.repository.name, (.subject.latest_comment_url // .subject.url // ""), .subject.type, .subject.title] | @tsv' <<<"$notifications")

      sketchybar -m "''${args[@]}" >/dev/null

      if [ "$count" -gt "$prev" ] 2>/dev/null || [ "$SENDER" = "forced" ]; then
        sketchybar --animate tanh 15 --set github.bell label.y_offset=5 label.y_offset=0
      fi
    }

    case "$SENDER" in
      routine | forced) update ;;
      mouse.entered) sketchybar --set "$NAME" popup.drawing=on ;;
      mouse.exited | mouse.exited.global) sketchybar --set "$NAME" popup.drawing=off ;;
    esac
  '';

  batteryPlugin = pkgs.writeShellScript "sketchybar-battery" ''
    info="$(pmset -g batt)"
    pct="$(grep -Eo '[0-9]+%' <<<"$info" | head -n1 | tr -d %)"
    [ -n "$pct" ] || exit 0

    color=${col.white}
    if [ "$pct" -ge 90 ]; then icon=􀛨
    elif [ "$pct" -ge 60 ]; then icon=􀺸
    elif [ "$pct" -ge 30 ]; then icon=􀺶
    elif [ "$pct" -ge 10 ]; then icon=􀛩; color=${col.orange}
    else icon=􀛪; color=${col.red}
    fi
    grep -q 'AC Power' <<<"$info" && icon=􀢋

    sketchybar --set "$NAME" icon="$icon" icon.color="$color"
  '';

  # The slider opens on a volume change and closes 2 seconds later.
  volumePlugin = pkgs.writeShellScript "sketchybar-volume" ''
    set_icon() {
      if [ "$1" -ge 66 ]; then icon=􀊩
      elif [ "$1" -ge 33 ]; then icon=􀊥
      elif [ "$1" -ge 1 ]; then icon=􀊡
      else icon=􀊣
      fi
      sketchybar --set volume_icon icon="$icon"
    }

    case "$SENDER" in
      forced)
        vol="$(osascript -e 'output volume of (get volume settings)')"
        sketchybar --set "$NAME" slider.percentage="$vol"
        set_icon "$vol"
        ;;
      volume_change)
        set_icon "$INFO"
        sketchybar --set "$NAME" slider.percentage="$INFO" \
          --animate tanh 30 --set "$NAME" slider.width=100
        sleep 2
        final="$(sketchybar --query "$NAME" | ${jq} -r '.slider.percentage')"
        if [ "$final" -eq "$INFO" ]; then
          sketchybar --animate tanh 30 --set "$NAME" slider.width=0
        fi
        ;;
      mouse.clicked)
        osascript -e "set volume output volume $PERCENTAGE"
        ;;
    esac
  '';

  # Left click: show or hide the slider. Right click or shift-click: a popup
  # with the output devices.
  volumeClick = pkgs.writeShellScript "sketchybar-volume-click" ''
    if [ "$BUTTON" = "right" ] || [ "$MODIFIER" = "shift" ]; then
      args=(--remove '/volume.device\..*/' --set "$NAME" popup.drawing=toggle)
      n=0
      current="$(${switchAudio} -t output -c)"
      while IFS= read -r device; do
        color=${col.grey}
        [ "$device" = "$current" ] && color=${col.white}
        args+=(--add item "volume.device.$n" "popup.$NAME"
          --set "volume.device.$n" label="$device" label.color="$color"
            click_script="${switchAudio} -s \"$device\" && sketchybar --set '/volume.device\..*/' label.color=${col.grey} --set \$NAME label.color=${col.white} --set $NAME popup.drawing=off")
        n=$((n + 1))
      done < <(${switchAudio} -a -t output)
      sketchybar -m "''${args[@]}" >/dev/null
    else
      width="$(sketchybar --query volume | ${jq} -r '.slider.width')"
      if [ "$width" -eq 0 ]; then
        sketchybar --animate tanh 30 --set volume slider.width=100
      else
        sketchybar --animate tanh 30 --set volume slider.width=0
      fi
    fi
  '';

  popupToggle = "sketchybar --set \\$NAME popup.drawing=toggle";
  appleOff = "sketchybar --set apple.logo popup.drawing=off";

  workspaceItems = lib.concatMapStrings (ws: ''
    sketchybar --add item space.${ws} left \
      --set space.${ws} \
        icon=${ws} \
        icon.padding_left=10 \
        icon.padding_right=15 \
        icon.highlight_color=${col.red} \
        padding_left=2 \
        padding_right=2 \
        label.padding_right=20 \
        label.font="sketchybar-app-font:Regular:16.0" \
        label.y_offset=-1 \
        label.background.height=26 \
        label.background.drawing=on \
        label.background.color=${col.bg2} \
        label.background.corner_radius=8 \
        label.drawing=off \
        drawing=off \
        click_script="${aerospace} workspace ${ws}"
  '') workspaces;
in
lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
  # The app icon font draws the workspace icons. The Nerd Font draws the
  # chevron after the workspaces.
  home.packages = [
    pkgs.nerd-fonts.jetbrains-mono
    appFont
  ];

  programs.sketchybar = {
    enable = true;
    configType = "bash";
    # Bash 3.2 in /bin is too old for the plugin scripts.
    extraPackages = [ pkgs.bash ];
    config = ''
      # The CPU helper reads these colors.
      export RED=${col.red} ORANGE=${col.orange} YELLOW=${col.yellow} LABEL_COLOR=${col.white}
      pkill -f sketchybar-cpu-helper
      ${cpuHelper}/bin/sketchybar-cpu-helper ${helperName} >/dev/null 2>&1 &

      sketchybar --bar \
          height=39 \
          color=${col.bar} \
          shadow=on \
          position=top \
          sticky=on \
          padding_right=10 \
          padding_left=10 \
          corner_radius=9 \
          y_offset=10 \
          margin=10 \
          blur_radius=20 \
          notch_width=0 \
        --default \
          updates=when_shown \
          icon.font="${font}:Bold:14.0" \
          icon.color=${col.white} \
          icon.padding_left=3 \
          icon.padding_right=3 \
          label.font="${font}:Semibold:13.0" \
          label.color=${col.white} \
          label.padding_left=3 \
          label.padding_right=3 \
          padding_right=3 \
          padding_left=3 \
          background.height=30 \
          background.corner_radius=9 \
          popup.background.border_width=2 \
          popup.background.corner_radius=9 \
          popup.background.border_color=${col.white} \
          popup.background.color=${col.black} \
          popup.background.shadow.drawing=on

      ### Left

      sketchybar --add item apple.logo left \
        --set apple.logo \
          icon=􀣺 \
          icon.font="${font}:Black:16.0" \
          icon.color=${col.green} \
          padding_right=15 \
          label.drawing=off \
          click_script="${popupToggle}" \
        --add item apple.prefs popup.apple.logo \
        --set apple.prefs icon=􀺽 label="Preferences" \
          click_script="open -a 'System Settings'; ${appleOff}" \
        --add item apple.activity popup.apple.logo \
        --set apple.activity icon=􀒓 label="Activity" \
          click_script="open -a 'Activity Monitor'; ${appleOff}" \
        --add item apple.lock popup.apple.logo \
        --set apple.lock icon=􀒳 label="Lock Screen" \
          click_script="pmset displaysleepnow; ${appleOff}"

      # AeroSpace sends these events. See programs.aerospace.settings below.
      sketchybar --add event aerospace_workspace_change \
        --add event aerospace_focus_change

      ${workspaceItems}

      sketchybar --add bracket spaces '/space\..*/' \
        --set spaces \
          background.color=${col.bg1} \
          background.border_color=${col.bg2} \
          background.border_width=2 \
          background.drawing=on

      # A hidden item updates all workspaces from one script.
      sketchybar --add item ws_watch left \
        --set ws_watch drawing=off updates=on script="${spacesPlugin}" \
        --subscribe ws_watch aerospace_workspace_change aerospace_focus_change \
          front_app_switched system_woke

      sketchybar --add item separator left \
        --set separator \
          icon= \
          icon.font="${nerdFont}:Regular:16.0" \
          icon.color=${col.white} \
          padding_left=17 \
          padding_right=10 \
          label.drawing=off \
          click_script="${aerospace} workspace-back-and-forth"

      sketchybar --add item layout left \
        --set layout \
          icon=􀧍 \
          icon.font="${font}:Bold:16.0" \
          icon.color=${col.orange} \
          icon.width=30 \
          label.drawing=off \
          updates=on \
          script="${layoutPlugin}" \
        --subscribe layout aerospace_focus_change front_app_switched mouse.clicked

      sketchybar --add item front_app left \
        --set front_app \
          icon.drawing=off \
          padding_left=0 \
          label.font="${font}:Black:12.0" \
          script='sketchybar --set $NAME label="$INFO"' \
        --subscribe front_app front_app_switched

      ### Right: items go from the right edge to the left.

      sketchybar --add item calendar right \
        --set calendar \
          icon.font="${font}:Black:12.0" \
          icon.padding_right=0 \
          label.width=45 \
          label.align=right \
          padding_left=15 \
          update_freq=30 \
          script="${calendarPlugin}" \
          click_script="open -a Calendar" \
        --subscribe calendar system_woke

      sketchybar --add event brew_update \
        --add item brew right \
        --set brew \
          icon=􀐛 \
          label=? \
          padding_right=10 \
          update_freq=3600 \
          script="${brewPlugin}" \
        --subscribe brew brew_update system_woke

      sketchybar --add item github.bell right \
        --set github.bell \
          update_freq=180 \
          icon.font="${font}:Bold:15.0" \
          icon=􀋚 \
          icon.color=${col.blue} \
          label=􀖇 \
          label.highlight_color=${col.blue} \
          popup.align=right \
          script="${githubPlugin}" \
          click_script="${popupToggle}" \
        --subscribe github.bell mouse.entered mouse.exited mouse.exited.global \
        --add item github.template popup.github.bell \
        --set github.template \
          drawing=off \
          background.corner_radius=12 \
          padding_left=7 \
          padding_right=7 \
          icon.background.height=2 \
          icon.background.y_offset=-12

      sketchybar --add item battery right \
        --set battery \
          icon.font="${font}:Regular:19.0" \
          padding_right=5 \
          padding_left=0 \
          label.drawing=off \
          update_freq=120 \
          updates=on \
          script="${batteryPlugin}" \
        --subscribe battery power_source_change system_woke

      sketchybar --add slider volume right \
        --set volume \
          updates=on \
          icon.drawing=off \
          label.drawing=off \
          padding_left=0 \
          padding_right=0 \
          slider.width=0 \
          slider.highlight_color=${col.blue} \
          slider.background.height=5 \
          slider.background.corner_radius=3 \
          slider.background.color=${col.bg2} \
          slider.knob=􀀁 \
          script="${volumePlugin}" \
        --subscribe volume volume_change mouse.clicked

      sketchybar --add item volume_icon right \
        --set volume_icon \
          icon=􀊩 \
          icon.font="${font}:Regular:16.0" \
          icon.width=30 \
          label.drawing=off \
          padding_left=8 \
          popup.align=right \
          click_script="${volumeClick}"

      sketchybar --add bracket status brew github.bell battery volume volume_icon \
        --set status \
          background.color=${col.bg1} \
          background.border_color=${col.bg2} \
          background.border_width=2

      sketchybar --add item cpu.top right \
        --set cpu.top \
          label.font="${font}:Semibold:7" \
          label=CPU \
          icon.drawing=off \
          width=0 \
          padding_right=15 \
          y_offset=6 \
        --add item cpu.percent right \
        --set cpu.percent \
          label.font="${font}:Heavy:12" \
          label=CPU \
          y_offset=-4 \
          padding_right=15 \
          width=55 \
          icon.drawing=off \
          update_freq=2 \
          mach_helper="${helperName}" \
        --add graph cpu.sys right 75 \
        --set cpu.sys \
          width=0 \
          graph.color=${col.red} \
          graph.fill_color=${col.red} \
          label.drawing=off \
          icon.drawing=off \
          background.height=30 \
          background.drawing=on \
          background.color=${col.transparent} \
        --add graph cpu.user right 75 \
        --set cpu.user \
          graph.color=${col.blue} \
          label.drawing=off \
          icon.drawing=off \
          background.height=30 \
          background.drawing=on \
          background.color=${col.transparent}

      sketchybar --update
    '';
  };

  programs.aerospace.settings = {
    # Room for the floating bar: 10px offset + 39px height + 8px gap = 57.
    # AeroSpace measures from the top of the usable area. On the built-in
    # (notched) display, macOS keeps a 32px notch strip out of that area even
    # when the menu bar hides, so that display needs 57 - 32 = 25.
    gaps.outer.top = lib.mkForce [
      { monitor.built-in = 25; }
      57
    ];

    # Tell SketchyBar when the focused workspace or window changes.
    exec-on-workspace-change = [
      "/bin/bash"
      "-c"
      "${sketchybar} --trigger aerospace_workspace_change FOCUSED_WORKSPACE=$AEROSPACE_FOCUSED_WORKSPACE"
    ];
    on-focus-changed = [ "exec-and-forget ${sketchybar} --trigger aerospace_focus_change" ];
  };
}
