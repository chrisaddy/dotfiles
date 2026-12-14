{
  config,
  lib,
  pkgs,
  ewm,
  ...
}:

let
  hmEmacs = config.home-manager.users.hyperprior.programs.emacs;
in
{
  imports = [
    ./hardware-configuration.nix
    ewm.nixosModules.default
  ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  networking.hostName = "thunk";
  networking.networkmanager.enable = true;

  time.timeZone = "America/New_York";
  i18n.defaultLocale = "en_US.UTF-8";

  # Swap Caps Lock and Escape on the ttys and in tuigreet. EWM uses the
  # same XKB options below; no X server is needed.
  services.xserver.xkb.options = "caps:swapescape";
  console.useXkbConfig = true;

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
    # EWM's clipboard bridge between Emacs and Wayland surfaces.
    wl-clipboard
    # EWM's brightness keys run it; volume keys use wpctl from PipeWire.
    brightnessctl
    # EWM spawns it when the first X11 client connects.
    xwayland-satellite
    ghostty
  ];

  programs.firefox.enable = true;

  # ── Desktop: EWM ──────────────────────────────────────────────────────────
  # The module also turns on services.graphical-desktop (Mesa, fonts,
  # PipeWire), polkit, xdg portals and gnome-keyring.
  nixpkgs.overlays = [ ewm.overlays.default ];
  programs.ewm = {
    enable = true;
    # Your Home Manager Emacs, whose default.el holds the whole config, rather
    # than the module's bare pgtk Emacs. It carries EWM (extraPackages below).
    emacsPackage = hmEmacs.finalPackage;
  };

  # greetd asks for the password on tty1 and starts the EWM session.
  services.greetd = {
    enable = true;
    settings.default_session.command = lib.concatStringsSep " " [
      "${pkgs.tuigreet}/bin/tuigreet"
      "--time"
      "--remember"
      "--asterisks"
      "--cmd /run/current-system/sw/bin/ewm-session"
    ];
  };

  home-manager.users.hyperprior = {
    programs.emacs = {
      # EWM needs a Wayland-native Emacs; home/programs/emacs.nix picks the
      # plain build everywhere else.
      package = lib.mkForce pkgs.emacs-pgtk;
      # Built against emacs-pgtk, like the package above.
      extraPackages = _: [ pkgs.ewm ];
      # EWM ignores XKB options unless the layout is explicit.
      extraConfig = lib.mkAfter ''
        (with-eval-after-load 'ewm
          (setopt ewm-input-config
                  '((keyboard :xkb-layouts "${config.services.xserver.xkb.layout}"
                              :xkb-options "${config.services.xserver.xkb.options}"))))
      '';
    };
    # EWM's Emacs is the daemon of the graphical session, on the default server
    # socket; Home Manager's emacs.service would fight it for that socket.
    services.emacs.enable = lib.mkForce false;
    # Keeps the default-directory of a terminal surface's buffer on the shell's
    # cwd. A no-op outside EWM (no WAYLAND_DISPLAY).
    programs.zsh.initContent = ''
      autoload -Uz add-zsh-hook
      source ${pkgs.ewm}/etc/emacs-ewm.zsh
    '';
  };

  # The NixOS release the machine was installed with; must match the
  # `system.stateVersion` in the installer's /etc/nixos/configuration.nix.
  # Never bump it on upgrade: it pins the on-disk format of stateful services,
  # not the package versions.
  system.stateVersion = "26.05";
}
