# The hyperprior role: Chris's own layer on top of dev, on every machine of
# his: his Neovim config, the AI coding agents, his work CLIs and scripts.
# Needs dev.
#
# Without it, dev still gives the languages and tools, with a plain Neovim
# and no AI tools at all. Keep anything AI-related here, never in dev.
{
  pkgs,
  lib,
  ...
}:
{
  imports = [
    ../users/hyperprior/neovim.nix
  ];

  home.packages = with pkgs; [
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
  ];

  # One definition for every shell: Home Manager merges home.shellAliases into
  # bash, zsh and nushell alike.
  home.shellAliases = {
    ccc = "claude --dangerously-skip-permissions";
  };
}
