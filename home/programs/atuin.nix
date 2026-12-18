{ ... }:
{
  # Shell history in SQLite, searched with ctrl-r. --disable-up-arrow keeps
  # the up arrow as the shell's own history step; only ctrl-r opens Atuin.
  # Sync is not set up: Atuin stays local until `atuin login` runs.
  programs.atuin = {
    enable = true;
    # zsh.nix sources an init script generated at build time instead.
    enableZshIntegration = false;
    enableBashIntegration = true;
    enableNushellIntegration = true;
    flags = [ "--disable-up-arrow" ];
    settings = {
      # Nix owns the version.
      update_check = false;
    };
  };
}
