{ pkgs, ... }:

{
  imports = [ ./hardware-configuration.nix ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  networking.hostName = "thunk";
  networking.networkmanager.enable = true;

  time.timeZone = "America/New_York";
  i18n.defaultLocale = "en_US.UTF-8";

  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      trusted-users = [ "@wheel" ];
    };
    # Hard-links identical store files after each build, so no timer is needed.
    optimise.automatic = true;
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
  };

  nixpkgs.config.allowUnfree = true;

  users.users.hyperprior = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "networkmanager"
    ];
    # zsh, not nushell: `nixos-rebuild --target-host`, bootstrap.sh and exevm
    # run commands as `ssh host "a && b"`, which nushell cannot parse. nu is
    # still installed by Home Manager and is one `nu` away.
    shell = pkgs.zsh;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGk8NduTCZhdl4eFIQ2bYj/RkYve8VPctYgviTgQ7G/Q"
    ];
  };
  # Login shells must be enabled system-wide, or /etc/shells lacks them and
  # the zsh completion and environment setup for the user is missing.
  programs.zsh.enable = true;

  # Remote `nixos-rebuild` and unattended activation need sudo without a TTY.
  # Password login is off (below), so the SSH key is the only way in.
  security.sudo.wheelNeedsPassword = false;

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  services.tailscale = {
    enable = true;
    # Opens Tailscale's WireGuard UDP port, so peers connect directly instead
    # of falling back to DERP relays.
    openFirewall = true;
  };

  # On by default; spelled out because SSH (services.openssh.openFirewall) and
  # Tailscale's UDP port are meant to be the only openings.
  networking.firewall.enable = true;

  environment.systemPackages = with pkgs; [
    git
    vim
    curl
  ];

  # The NixOS release the machine was installed with; must match the
  # `system.stateVersion` in the installer's /etc/nixos/configuration.nix.
  # Never bump it on upgrade: it pins the on-disk format of stateful services,
  # not the package versions.
  system.stateVersion = "26.11";
}
