# Machines where code gets written, the exe.dev VMs included: the editors,
# the language toolchains and the agent CLIs.
{
  pkgs,
  lib,
  autolith,
  windowsProfile,
  ...
}:
let
  isLinux = pkgs.stdenv.hostPlatform.isLinux;
in
{
  imports = [
    ../programs/bend.nix
    ../programs/emacs.nix
    ../programs/neovim.nix
  ]
  # mise is for work projects, which live on the WSL box only.
  ++ lib.optional (windowsProfile != null) ../programs/mise.nix;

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
      codegraph
      duckdb
      worktrunk
      worktrunk-sync

      claude-code
      omp
      # Claude Code's PreToolUse hook calls `rtk`. The hook's non-interactive
      # zsh only gets home.sessionPath, so rtk must live in the profile.
      rtk

      # Development
      hunk
      nodejs
      pnpm
      sqlite
      newman
      pre-commit

      cf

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
      # devenv 2.2.1+ vendors its own bin/secretspec, which collides with the
      # standalone package in buildEnv. hiPrio keeps this explicit 0.17.0 as
      # the one on PATH.
      (lib.hiPrio secretspec)
    ]
    ++ lib.optional (autolith.packages ? ${pkgs.stdenv.hostPlatform.system})
      autolith.packages.${pkgs.stdenv.hostPlatform.system}.default
    ++ lib.optionals isLinux [
      # Both wrappers ship bin/cc, c++ and cpp, and nixpkgs already marks gcc
      # lowPrio, so it ties with clang in buildEnv. hiPrio keeps those names
      # on gcc; `clang` itself is unaffected.
      (lib.hiPrio gcc)
    ];

  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
    NPM_CONFIG_PREFIX = "$HOME/.npm-global";
  };

  home.sessionPath = [ "$HOME/.npm-global/bin" ];

  # One definition for every shell: Home Manager merges home.shellAliases into
  # bash, zsh and nushell alike.
  home.shellAliases = {
    ccc = "claude --dangerously-skip-permissions";
  };
}
