# foot, a Wayland terminal (Linux, desktop role); Hyprland opens it on
# Alt+Return.
#
# Copy and paste: selecting text copies it, to both the clipboard and the
# primary selection. Ctrl+Shift+V (or Shift+Insert) pastes the clipboard,
# the middle mouse button the selection. Ctrl+Shift+C copies too.
#
# Links: foot has no click-to-open (its author declined it). Ctrl+Shift+O
# labels every link on screen with letters; type a label to open that link
# in the default browser. Ctrl+Shift+Y does the same but copies the link.
{ pkgs, lib, ... }:
lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
  home.packages = [ pkgs.foot ];

  xdg.configFile."foot/foot.ini".text = ''
    # Since foot 1.25 the palette lives in colors-dark / colors-light; the old
    # [colors] section is a deprecated alias. alpha is the background only:
    # text stays opaque.
    [main]
    font=monospace:size=20
    selection-target=both

    [url]
    # Links that programs mark up (OSC 8: ls --hyperlink, gcc, gh, delta)
    # stay underlined, so they can be seen without entering URL mode.
    osc8-underline=always

    [key-bindings]
    clipboard-paste=Control+Shift+v XF86Paste Shift+Insert
    # Shift+Insert pasted the primary selection by default; the middle mouse
    # button still does.
    primary-paste=none
    show-urls-launch=Control+Shift+o
    show-urls-copy=Control+Shift+y

    [colors-dark]
    alpha=0.85
  '';
}
