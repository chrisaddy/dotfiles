{
  pkgs,
  ...
}:
{
  programs.emacs = {
    enable = true;
    package = pkgs.emacs;
    extraPackages = epkgs: [
      epkgs.nix-mode
      epkgs.nixfmt
      epkgs.evil
      epkgs.tokyo-night
      epkgs.undo-tree
      epkgs.undo-fu
    ];
  extraConfig = ''
    (menu-bar-mode -1)
    (evil-mode 1)
    (load-theme 'tokyo-night t)
  '';
  };

  # The daemon runs as a systemd user service on Linux (started through a login
  # shell, so it sees the Nix profile's PATH) and as a launchd agent on macOS.
  services.emacs.enable = true;

  # `-c` opens a new frame the way plain `emacs` would: graphical when the
  # client has a DISPLAY, a terminal frame otherwise; `emacs -nw` still works.
  # Aliases only reach interactive shells, so `emacs --batch` in scripts keeps
  # running the real binary.
  home.shellAliases.emacs = "emacsclient -c -nw";
}
