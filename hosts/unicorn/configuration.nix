# Willa's ThinkPad. Two users:
#
# - willa: the everyday account. Not in wheel, so no sudo; the parental
#   controls in ./parental-controls.nix apply to her.
# - hyperprior: maintenance, mostly over SSH (key only, passwordless sudo),
#   as on thunk. `sudo nixos-rebuild switch --flake ~/dotfiles#unicorn`.
#
# The desktop is the same as thunk's (../common/desktops.nix): niri by
# default, Hyprland and ratspace one F3 away in the greeter. thunk's tuning
# that is specific to its hardware or to how Chris works (zen kernel and
# sched_ext, the /etc overlay, keyd home-row mods, Mullvad, Syncthing, DLNA
# ports) is left out.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  hasHardwareConfig = builtins.pathExists ./hardware-configuration.nix;
in
{
  imports = [
    ../common/desktops.nix
    ../common/performance.nix
    ../common/io-client.nix
    ./parental-controls.nix
  ]
  # Generated on the laptop; see the assertion below.
  ++ lib.optional hasHardwareConfig ./hardware-configuration.nix;

  assertions = [
    {
      assertion = hasHardwareConfig;
      message = ''
        hosts/unicorn/hardware-configuration.nix is missing. On unicorn, run
        `nixos-generate-config --show-hardware-config`, save the output there
        and `git add` it: flakes ignore untracked files.
      '';
    }
  ];

  # hardware-configuration.nix sets this too. Without that file, evaluation
  # would stop here, before the assertion above could say what is missing.
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  # Keep a few generations in the boot menu, so a bad switch is one reboot
  # away from undone even when hyperprior is not around.
  boot.loader.systemd-boot.configurationLimit = 10;

  fileSystems = lib.mkIf hasHardwareConfig { "/".options = [ "noatime" ]; };
  boot.tmp.useTmpfs = true;
  systemd.services.nix-daemon.environment.TMPDIR = "/var/tmp";

  # ── Power ────────────────────────────────────────────────────────────────
  services.power-profiles-daemon.enable = false;
  services.tlp = {
    enable = true;
    settings = {
      CPU_ENERGY_PERF_POLICY_ON_AC = "balance_performance";
      CPU_ENERGY_PERF_POLICY_ON_BAT = "power";
      PLATFORM_PROFILE_ON_AC = "balanced";
      PLATFORM_PROFILE_ON_BAT = "low-power";
      RUNTIME_PM_ON_BAT = "auto";
      # Charge to 80% and resume below 75%, to slow battery wear.
      # `sudo tlp fullcharge` charges to 100% once.
      START_CHARGE_THRESH_BAT0 = 75;
      STOP_CHARGE_THRESH_BAT0 = 80;
    };
  };
  services.thermald.enable = true;
  services.upower.enable = true;

  networking.hostName = "unicorn";
  networking.networkmanager.enable = true;
  systemd.services.NetworkManager-wait-online.enable = false;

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
    optimise.automatic = true;
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
  };

  nixpkgs.config.allowUnfree = true;

  # Passwords are set once by hand (`sudo passwd willa`, `sudo passwd
  # hyperprior`) and kept in /etc/shadow; this host has no /etc overlay.
  # hyperprior needs one too: polkit asks for a wheel user's password when
  # willa does something that needs admin rights.
  users.users.willa = {
    isNormalUser = true;
    description = "Willa";
    # networkmanager lets her join Wi-Fi networks. DNS stays filtered on any
    # network (see ./parental-controls.nix).
    extraGroups = [ "networkmanager" ];
    shell = pkgs.zsh;
  };

  users.users.hyperprior = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "networkmanager"
    ];
    # zsh, for the same reason as on thunk: `ssh host "a && b"`.
    shell = pkgs.zsh;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGk8NduTCZhdl4eFIQ2bYj/RkYve8VPctYgviTgQ7G/Q"
    ];
  };
  programs.zsh.enable = true;

  # Only wheel (hyperprior) has sudo, and SSH is key-only, as on thunk.
  security.sudo.wheelNeedsPassword = false;

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      # willa has no key here; this keeps it that way.
      AllowUsers = [ "hyperprior" ];
    };
  };

  # How hyperprior reaches the laptop from anywhere:
  # `ssh hyperprior@unicorn.tail27c5.ts.net`. Run `sudo tailscale up` once.
  services.tailscale = {
    enable = true;
    openFirewall = true;
  };

  networking.firewall.enable = true;

  environment.systemPackages = with pkgs; [
    git
    vim
    curl
  ];

  # Firefox is the system's, so its enterprise policies (in
  # ./parental-controls.nix) apply to every profile.
  programs.firefox.enable = true;

  desktops.wallpaper = ../../bg/a_motorcycle_parked_outside_a_restaurant.jpg;

  # Every session is Wayland-only, as on thunk. hyperprior has no desktop
  # role and uses Emacs over SSH, so the terminal build is enough there.
  home-manager.users.willa.programs.emacs.package = lib.mkForce pkgs.emacs-pgtk;
  home-manager.users.hyperprior.programs.emacs.package = lib.mkForce pkgs.emacs-nox;

  # base.nix gives every user Chris's git identity.
  home-manager.users.willa.programs.git.settings.user = lib.mkForce {
    name = "Willa";
    email = "willa@unicorn";
  };

  # Must match `system.stateVersion` in the installer's
  # /etc/nixos/configuration.nix. Never bump it on upgrade.
  system.stateVersion = "26.05";
}
