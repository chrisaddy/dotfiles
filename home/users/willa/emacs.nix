# Willa's Emacs (the willa role). The configuration itself is ./init.el,
# linked to ~/.emacs.d/init.el. It starts with built-in features only, for
# her to grow.
{ ... }:
{
  programs.emacs = {
    enable = true;
    # Packages from ELPA and MELPA go here, for example:
    #   extraPackages = epkgs: [ epkgs.magit ];
    # and then (require 'magit) or settings for it in init.el.
    extraPackages = epkgs: [ ];
  };

  home.file.".emacs.d/init.el".source = ./init.el;
}
