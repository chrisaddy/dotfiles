# The willa role: Willa's own layer on top of dev, the counterpart of the
# hyperprior role. It is her repo, github:chrisaddy/willa-dotfiles (private),
# a flake input: her starter Emacs and Neovim configs, which she grows. Her
# commits reach unicorn when the input is updated (`nix flake update
# willa-dotfiles`), so review the diff first. Needs dev; not together with
# hyperprior. Only unicorn passes `willa-dotfiles` in extraSpecialArgs.
{ willa-dotfiles, ... }:
{
  imports = [ willa-dotfiles.homeModules.default ];
}
