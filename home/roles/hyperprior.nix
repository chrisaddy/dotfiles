# The hyperprior role: Chris's own layer on top of dev, on every machine of his: his Emacs and
# Neovim configs, the AI coding agents, his work CLIs and scripts. Needs dev.
#
# Without it (willa on unicorn) dev still gives the languages and tools, with
# a plain Emacs and Neovim and no config, to build up from scratch, and no
# AI tools at all. Keep anything AI-related here, never in dev.
{
  pkgs,
  lib,
  autolith,
  ...
}:
{
  imports = [
    ../users/hyperprior/emacs.nix
    ../users/hyperprior/neovim.nix
  ];

  home.packages =
    with pkgs;
    [
      # AI coding agents and the tools built around them.
      claude-code
      omp
      # Claude Code's PreToolUse hook calls `rtk`. The hook's non-interactive
      # zsh only gets home.sessionPath, so rtk must live in the profile.
      rtk
      worktrunk
      worktrunk-sync
      hunk

      cf
      # devenv 2.2.1+ vendors its own bin/secretspec, which collides with the
      # standalone package in buildEnv. hiPrio keeps this explicit 0.17.0 as
      # the one on PATH.
      (lib.hiPrio secretspec)
    ]
    ++ lib.optional (autolith.packages ? ${pkgs.stdenv.hostPlatform.system})
      autolith.packages.${pkgs.stdenv.hostPlatform.system}.default;

  # One definition for every shell: Home Manager merges home.shellAliases into
  # bash, zsh and nushell alike.
  home.shellAliases = {
    ccc = "claude --dangerously-skip-permissions";
  };
}
