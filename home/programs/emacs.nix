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
    (evil-mode 1)
    (load-theme 'tokyo-night)
  '';
  };
}
