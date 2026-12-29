# Machines where code gets written, the exe.dev VMs included: the editors
# and the language toolchains. Nothing here is AI-related. The editor
# config comes from the hyperprior role (Chris's, with the AI tools); without
# it, Neovim is plain.
{
  pkgs,
  lib,
  hasRole,
  ...
}:
let
  isLinux = pkgs.stdenv.hostPlatform.isLinux;
  configuredEditors = hasRole "hyperprior";
in
{
  imports = [
    ../programs/bend.nix
  ];

  # The old mise module wrote nu's activation script into the vendor
  # autoload dir. mise is gone, so a leftover copy would call a missing
  # `mise` in every new nu shell.
  home.activation.removeMiseAutoload = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run rm -f "$HOME/.local/share/nushell/vendor/autoload/mise.nu" \
      "$HOME/Library/Application Support/nushell/vendor/autoload/mise.nu"
  '';

  home.packages =
    with pkgs;
    [
      duckdb

      # Development
      nodejs
      pnpm
      sqlite
      pre-commit

      quint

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
      # devenv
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
