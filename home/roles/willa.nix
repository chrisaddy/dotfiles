# The willa role: Willa's own layer on top of dev, the counterpart of the
# hyperprior role. Her starter Emacs and Neovim configs, in home/users/willa,
# which she grows herself. Needs dev; not together with hyperprior.
{ ... }:
{
  imports = [
    ../users/willa/emacs.nix
    ../users/willa/neovim.nix
  ];
}
