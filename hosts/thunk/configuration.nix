{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ./hardware-configuration.nix
    ../common/desktops.nix
    ../common/performance.nix
    ../common/io-client.nix
  ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  # No boot menu wait (it cost 3.5 s). Hold Space while the machine starts
  # to get the menu, e.g. to boot an older generation.
  boot.loader.timeout = 0;

  # ── Boot and activation ──────────────────────────────────────────────────
  # The initrd is systemd-based (the only kind now), which /etc as an
  # overlay needs.
  boot.initrd.compressor = "zstd";
  # /etc as an overlay, and userborn for users and groups, in place of the
  # Perl scripts that rewrote both on every activation.
  #
  # Turning the overlay on hides the old /etc on the root disk: its writable
  # layer (/.rw-etc/upper) starts empty, so /etc/shadow, NetworkManager's
  # Wi-Fi profiles, the SSH host keys and /etc/machine-id do not carry over.
  # The login password therefore comes from hashedPasswordFile on the user
  # below, outside /etc, so a fresh /etc can never lock the account again.
  # To change it, rewrite that file; a plain `passwd` lasts until next boot.
  system.etc.overlay.enable = true;
  services.userborn.enable = true;

  # Desktop-latency kernel, with sched_ext. scx_lavd is a scheduler built for
  # interactive use that also saves power when the machine is lightly
  # loaded. `scxctl` switches schedulers or modes at runtime; stopping
  # scx-loader falls back to the kernel's own scheduler.
  boot.kernelPackages = pkgs.linuxPackages_zen;
  services.scx-loader = {
    enable = true;
    config.default_sched = "scx_lavd";
  };

  boot.kernelParams = [
    # Framebuffer compression on the UHD 620: less memory traffic per frame.
    "i915.enable_fbc=1"
    # Lets the kernel batch timer work onto CPUs that are already awake.
    "workqueue.power_efficient=1"
  ];

  fileSystems."/".options = [ "noatime" ];

  # /tmp in RAM. Nix builds keep using the disk, so a big build cannot fill
  # memory.
  boot.tmp.useTmpfs = true;
  systemd.services.nix-daemon.environment.TMPDIR = "/var/tmp";

  # ── Power ────────────────────────────────────────────────────────────────
  # TLP for the whole machine: CPU energy policy, PCIe and USB runtime power,
  # Wi-Fi power saving and the ThinkPad charge thresholds. It replaces
  # power-profiles-daemon, which must stay off.
  services.power-profiles-daemon.enable = false;
  services.tlp = {
    enable = true;
    settings = {
      CPU_ENERGY_PERF_POLICY_ON_AC = "balance_performance";
      CPU_ENERGY_PERF_POLICY_ON_BAT = "power";
      PLATFORM_PROFILE_ON_AC = "balanced";
      PLATFORM_PROFILE_ON_BAT = "low-power";
      RUNTIME_PM_ON_BAT = "auto";
      # Charging stops at 80% and starts again below 75%, which slows the
      # battery's wear. `sudo tlp fullcharge` charges to 100% once. The
      # T480 names the internal battery BAT0 and the removable one BAT1.
      START_CHARGE_THRESH_BAT0 = 75;
      STOP_CHARGE_THRESH_BAT0 = 80;
      START_CHARGE_THRESH_BAT1 = 75;
      STOP_CHARGE_THRESH_BAT1 = 80;
    };
  };
  # Keeps the CPU out of thermal throttling by managing it earlier and more
  # gently than the firmware does.
  services.thermald.enable = true;
  # Battery state for Waybar and WirePlumber (which logged its absence).
  services.upower.enable = true;

  # Hardware video decoding (VA-API) on the UHD 620, for Firefox and mpv:
  # a video played on the GPU's decoder uses a fraction of the power.
  hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];
  environment.sessionVariables.LIBVA_DRIVER_NAME = "iHD";

  networking.hostName = "thunk";
  networking.networkmanager.enable = true;
  # Boot waited 5.5 s for a network connection that nothing here needs at
  # boot: Tailscale and Syncthing connect whenever the network comes up.
  systemd.services.NetworkManager-wait-online.enable = false;

  time.timeZone = "America/New_York";
  i18n.defaultLocale = "en_US.UTF-8";

  # Swap Caps Lock and Escape on the ttys and in tuigreet; no X server is
  # needed. ratspace reads it from here too (XKB_DEFAULT_OPTIONS, set by its
  # session script); Hyprland sets the same option in its own config.
  services.xserver.xkb.options = "caps:swapescape";
  console.useXkbConfig = true;

  # Wait for a full hold so overlapping taps still type both characters.
  services.keyd = {
    enable = true;
    keyboards.default.settings.main = lib.mapAttrs (key: modifier: "overloadt(${modifier}, ${key}, 200)") {
      a = "shift";
      s = "meta";
      d = "control";
      f = "alt";
      j = "alt";
      k = "control";
      l = "meta";
      semicolon = "shift";
    };
  };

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
    # The login password, as a yescrypt hash, kept out of this public repo
    # and out of /etc (which the overlay can reset). Userborn applies it at
    # every boot and switch, overriding `passwd`. Create it once with:
    #   sudo install -d -m 700 /var/lib/secrets
    #   mkpasswd -m yescrypt | sudo tee /var/lib/secrets/hyperprior.hash >/dev/null
    #   sudo chmod 600 /var/lib/secrets/hyperprior.hash
    # If the file is missing, an existing account keeps its current password.
    hashedPasswordFile = "/var/lib/secrets/hyperprior.hash";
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

  # Mullvad VPN: the daemon plus the desktop app. The module also turns on
  # systemd-resolved, which Mullvad uses to set its DNS servers. While
  # connected, Mullvad's firewall can cut off the tailnet (and with it SSH):
  # test from the keyboard first.
  services.mullvad-vpn = {
    enable = true;
    gui.enable = true;
  };

  # On by default; spelled out because SSH (services.openssh.openFirewall),
  # Tailscale's UDP port and Syncthing's ports are meant to be the only
  # openings.
  networking.firewall.enable = true;

  # Syncthing (home/programs/syncthing.nix) syncs ~/notes with the other
  # devices: 22000 TCP/UDP for sync connections, 21027 UDP for LAN discovery.
  networking.firewall.allowedTCPPorts = [ 22000 ];
  networking.firewall.allowedUDPPorts = [
    22000
    21027
  ];

  # DLNA casting with go2tv (desktop role) to the Samsung TV, on the home
  # Wi-Fi only. The TV fetches the media from go2tv's HTTP server, which
  # takes port 3500 or, if that is busy, the next free one. Device discovery
  # (go2tv -l, and the GUI's device list) gets unicast SSDP replies from the
  # TVs' port 1900, which conntrack does not match to the multicast search.
  # Mullvad blocks the LAN unless `mullvad lan set allow` (or disconnected).
  networking.firewall.interfaces.wlp3s0.allowedTCPPortRanges = [
    {
      from = 3500;
      to = 3509;
    }
  ];
  networking.firewall.extraCommands = ''
    iptables -I nixos-fw -i wlp3s0 -p udp --sport 1900 -j nixos-fw-accept
  '';
  networking.firewall.extraStopCommands = ''
    iptables -D nixos-fw -i wlp3s0 -p udp --sport 1900 -j nixos-fw-accept || true
  '';

  environment.systemPackages = with pkgs; [
    git
    vim
    curl
    qbittorrent
    # `set-password`: the way to change the login password, since `passwd`
    # alone is undone at the next boot (see hashedPasswordFile above). It
    # writes a new hash to that file and applies it to /etc/shadow at once.
    (writers.writeNuBin "set-password" ''
      let user = "hyperprior"
      let file = "${config.users.users.hyperprior.hashedPasswordFile}"
      let pw = (input -s $"New password for ($user): ")
      print ""
      let again = (input -s "Retype it: ")
      print ""
      if $pw != $again { error make { msg: "the passwords differ; nothing changed" } }
      if ($pw | is-empty) { error make { msg: "empty password; nothing changed" } }
      let hash = ($pw | ^${lib.getExe mkpasswd} --stdin -m yescrypt | str trim)
      ^sudo install -d -m 700 ($file | path dirname)
      $hash | ^sudo sh -c $"umask 077 && cat > '($file)'"
      $"($user):($hash)" | ^sudo ${shadow}/bin/chpasswd -e
      print $"Saved to ($file) and applied now."
    '')
  ];

  programs.firefox = {
    enable = true;
    # Decode video on the GPU through VA-API (intel-media-driver, above).
    preferences."media.ffmpeg.vaapi.enabled" = true;
  };

  # ── Desktop ──────────────────────────────────────────────────────────────
  # ratspace, Hyprland and the greeter (F3 picks the session) come from
  # ../common/desktops.nix. ratspace is the session until another is picked once.
  desktops.wallpaper = ../../bg/a_motorcycle_parked_outside_a_restaurant.jpg;

  # Every session here is Wayland-only, so use the Wayland-native Emacs;
  # home/users/hyperprior/emacs.nix picks the plain build everywhere else.
  home-manager.users.hyperprior.programs.emacs.package = lib.mkForce pkgs.emacs-pgtk;

  # The NixOS release the machine was installed with; must match the
  # `system.stateVersion` in the installer's /etc/nixos/configuration.nix.
  # Never bump it on upgrade: it pins the on-disk format of stateful services,
  # not the package versions.
  system.stateVersion = "26.05";
}
