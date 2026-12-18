{...}: {
  programs.zoxide = {
    enable = true;
    # zsh.nix sources an init script generated at build time instead.
    enableZshIntegration = false;
  };
}
