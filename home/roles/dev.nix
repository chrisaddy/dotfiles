# Machines where code gets written, the exe.dev VMs included: the editors
# and the language toolchains. Nothing here is AI-related. The editor
# configs come from the hyperprior role (Chris's, with the AI tools) or the
# willa role (her own repo); with neither, Emacs and Neovim are plain.
{
  pkgs,
  lib,
  windowsProfile,
  hasRole,
  ...
}:
let
  isLinux = pkgs.stdenv.hostPlatform.isLinux;
  configuredEditors = hasRole "hyperprior" || hasRole "willa";
in
{
  imports = [
    ../programs/bend.nix
  ]
  # mise is for work projects, which live on the WSL box only.
  ++ lib.optional (windowsProfile != null) ../programs/mise.nix;

  # Plain editors: only the programs. ~/.emacs.d and ~/.config/nvim are left
  # empty, for a config written by hand. The hyperprior role
  # (home/users/hyperprior) and the willa role (the willa-dotfiles repo)
  # replace both. Neovim is the bare package, because programs.neovim
  # writes its own ~/.config/nvim/init.lua.
  programs.emacs.enable = true;

  # mise.nix writes nu's activation script into the vendor autoload dir at
  # shell start. Where mise is gone, a leftover copy would call a missing
  # `mise` in every new nu shell.
  home.activation.removeMiseAutoload = lib.mkIf (windowsProfile == null) (
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run rm -f "$HOME/.local/share/nushell/vendor/autoload/mise.nu" \
        "$HOME/Library/Application Support/nushell/vendor/autoload/mise.nu"
    ''
  );

  home.packages =
    with pkgs;
    [
      duckdb

      # Development
      nodejs
      pnpm
      sqlite
      pre-commit

      # python
      ruff
      basedpyright
      pyright

      # C
      clang

      # Rust
      cargo
      rustc
      cargo-clean-recursive

      # Nix
      devenv
    ]
    ++ lib.optionals isLinux [
      # Both wrappers ship bin/cc, c++ and cpp, and nixpkgs already marks gcc
      # lowPrio, so it ties with clang in buildEnv. hiPrio keeps those names
      # on gcc; `clang` itself is unaffected.
      (lib.hiPrio gcc)
    ]
    ++ lib.optional (!configuredEditors) neovim;

  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
    NPM_CONFIG_PREFIX = "$HOME/.npm-global";
  };

  home.sessionPath = [ "$HOME/.npm-global/bin" ];
}
