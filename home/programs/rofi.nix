# rofi's look (Linux, desktop role). hosts/common/desktops.nix installs rofi
# and the Hyprland and niri binds open it. The theme copies waybar's
# (waybar.nix): Tokyo Night storm, translucent rounded pills, and the purple
# accent of the active workspace for the selected entry.
{ pkgs, lib, ... }:
lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
  xdg.configFile."rofi/config.rasi".text = ''
    configuration {
      modi: "drun,run,window";
      show-icons: true;
      display-drun: "apps";
      display-run: "run";
      display-window: "windows";
      drun-display-format: "{name}";
    }

    * {
      bg:       rgba(36, 40, 59, 88%);
      bg-alt:   rgba(26, 27, 38, 70%);
      fg:       #c0caf5;
      fg-dim:   #a9b1d6;
      purple:   rgba(187, 154, 247, 88%);
      cyan:     rgba(125, 207, 255, 90%);
      ink:      #151521;

      font: "DejaVu Sans Mono Bold 12";
      background-color: transparent;
      text-color: @fg;
      border: 0;
      margin: 0;
      padding: 0;
      spacing: 0;
    }

    window {
      width: 640px;
      location: center;
      background-color: @bg;
      border-radius: 16px;
      padding: 14px;
    }

    mainbox { spacing: 12px; children: [ inputbar, listview, mode-switcher ]; }

    inputbar {
      background-color: @bg-alt;
      border-radius: 16px;
      padding: 4px;
      spacing: 10px;
      children: [ prompt, entry ];
    }
    prompt {
      background-color: @purple;
      text-color: @ink;
      border-radius: 13px;
      padding: 6px 14px;
    }
    entry {
      padding: 6px 0;
      placeholder: "search";
      placeholder-color: @fg-dim;
      cursor: text;
    }

    listview { lines: 8; columns: 1; fixed-height: true; scrollbar: false; spacing: 4px; }

    element { padding: 8px 12px; spacing: 12px; border-radius: 13px; }
    element normal.normal, element alternate.normal { text-color: @fg-dim; }
    element selected.normal { background-color: @purple; text-color: @ink; }
    element normal.urgent, element alternate.urgent { text-color: #f7768e; }
    element normal.active, element alternate.active { text-color: #7dcfff; }
    element selected.urgent { background-color: #f7768e; text-color: @ink; }
    element selected.active { background-color: @cyan; text-color: @ink; }
    element-icon { size: 22px; vertical-align: 0.5; }
    element-text { text-color: inherit; vertical-align: 0.5; }

    mode-switcher { spacing: 6px; }
    button { padding: 6px; border-radius: 13px; background-color: @bg-alt; text-color: @fg-dim; }
    button selected { background-color: @cyan; text-color: @ink; }

    message { background-color: @bg-alt; border-radius: 13px; padding: 8px 12px; }
    textbox { text-color: @fg; }
  '';
}
