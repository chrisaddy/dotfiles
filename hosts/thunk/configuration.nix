{
  config,
  lib,
  pkgs,
  ewm,
  ...
}:

let
  hmEmacs = config.home-manager.users.hyperprior.programs.emacs;
  trim = pkgs.runCommandCC "ewm-trim.so" {
    nativeBuildInputs = [ pkgs.pkg-config ];
    buildInputs = [ pkgs.gtk3 ];
  } ''
    $CC -O2 -Wall -shared -fPIC -I${pkgs.emacs-pgtk}/include \
      ${./ewm-trim.c} -o "$out" $(pkg-config --cflags --libs gtk+-3.0)
  '';
in
{
  imports = [
    ./hardware-configuration.nix
    ../common/desktops.nix
    ../common/performance.nix
    ../common/io-client.nix
    ewm.nixosModules.default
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
  # Perl scripts that rewrote both on every activation. Passwords set with
  # `passwd` are kept: users.mutableUsers stays on.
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

  # Swap Caps Lock and Escape on the ttys and in tuigreet. EWM uses the
  # same XKB options below; no X server is needed.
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

  environment.systemPackages = with pkgs; [
    git
    vim
    curl
    ghostty
    qbittorrent
    # Uses NetworkManager (enabled above) and gnome-keyring for its login.
    proton-vpn
  ];

  programs.firefox = {
    enable = true;
    # Decode video on the GPU through VA-API (intel-media-driver, above).
    preferences."media.ffmpeg.vaapi.enabled" = true;
  };

  # ── Desktop: EWM ──────────────────────────────────────────────────────────
  # The module also turns on services.graphical-desktop (Mesa, fonts,
  # PipeWire), polkit, xdg portals and gnome-keyring.
  nixpkgs.overlays = [
    ewm.overlays.default
    (_: prev: {
      # EWM paints opaque bands over the wallpaper in panel-exclusive zones.
      # Keep the reserved space, but only paint the bands without a wallpaper.
      ewm = prev.ewm.overrideAttrs (old: let
        patchCore = dep: if dep.pname != "ewm-core" then dep else
          dep.overrideAttrs (core: {
            postPatch = (core.postPatch or "") + ''
              substituteInPlace src/render.rs --replace-fail \
                'let zones = panel_zones(output_size, geo.working_area);' \
                'let zones = if layers.background.is_empty() {
                    panel_zones(output_size, geo.working_area)
                } else {
                    Vec::new()
                };'
            '';
          });
      in {
        packageRequires = map patchCore old.packageRequires;
      });
    })
  ];
  programs.ewm = {
    enable = true;
    # Your Home Manager Emacs, whose default.el holds the whole config, rather
    # than the module's bare pgtk Emacs. It carries EWM (extraPackages below).
    emacsPackage = hmEmacs.finalPackage;
  };

  # niri, Hyprland and the greeter (F3 picks the session) come from
  # ../common/desktops.nix, as do wl-clipboard (EWM's clipboard bridge),
  # brightnessctl (its brightness keys) and xwayland-satellite. EWM stays the
  # session until another is picked once.
  desktops = {
    defaultSession = "/run/current-system/sw/bin/ewm-session";
    wallpaper = ../../bg/a_motorcycle_parked_outside_a_restaurant.jpg;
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
          ;; Fit the text as well as the frame's 12px bottom divider.
          (setopt which-key-allow-imprecise-window-fit nil
                  which-key-max-display-columns 5)

          ;; Let General resolve the leader even with a Wayland client focused.
          (keymap-set ewm-mode-map "M-SPC" (ewm-key :intercept :fullscreen))

          (defun my/ewm-launch-case-sensitive (launch)
            (let ((completion-ignore-case nil))
              (funcall launch)))
          (advice-add 'ewm-launch-app :around #'my/ewm-launch-case-sensitive)

          (defun my/ewm-launch-firefox ()
            (interactive)
            (ewm-launch-xdg-command "Firefox"))
          (keymap-set ewm-mode-map "s-b" (ewm-key #'my/ewm-launch-firefox))

          (defun my/ewm-split-vterm (side)
            "Open a fresh terminal on SIDE in the invoking pane's directory."
            ;; Shift alternates against this pane's parent split, not a global counter.
            (interactive
             (list (if (and (memq 'shift (event-modifiers last-command-event))
                            (window-combined-p nil t))
                       'below 'right)))
            ;; Nu can change directory without updating vterm's default-directory.
            (let* ((shell (and (derived-mode-p 'vterm-mode)
                               (not (file-remote-p default-directory))
                               (get-buffer-process (current-buffer))))
                   (cwd (and shell (file-symlink-p (format "/proc/%d/cwd" (process-id shell)))))
                   (default-directory (if cwd (file-name-as-directory cwd) default-directory)))
              (select-window (split-window nil nil side))
              (vterm (format "*vterm %s*" (abbreviate-file-name default-directory)))))
          (keymap-set ewm-mode-map "s-<return>" (ewm-key #'my/ewm-split-vterm))
          (keymap-set ewm-mode-map "S-s-<return>" (ewm-key #'my/ewm-split-vterm))

          (defun my/ewm-close-pane ()
            "Hide a terminal without killing its shell; otherwise close the workspace."
            (interactive)
            (cond ((not (derived-mode-p 'vterm-mode)) (ewm-frame-close))
                  ((one-window-p t) (bury-buffer))
                  (t (delete-window))))
          (keymap-set ewm-mode-map "s-w" (ewm-key #'my/ewm-close-pane))

          (defun my/ewm-cross-workspace (frame direction)
            "Enter the facing edge of the adjacent workspace on FRAME's output."
            (let* ((strip (ewm--strip-frames (ewm--frame-output frame)))
                   (left (eq direction 'left))
                   (target (cadr (memq frame (if left (nreverse strip) strip)))))
              (when target
                (let ((edge (if left 'right 'left))
                      (pane (frame-selected-window target))
                      next)
                  (while (setq next (window-in-direction edge pane))
                    (setq pane next))
                  (set-frame-selected-window target pane)
                  (select-frame-set-input-focus target)))))

          (defconst my/ewm-pane-directions
            '((?h . left) (?j . below) (?k . above) (?l . right)))

          (defun my/ewm-focus-pane (direction)
            "Focus a neighbor, crossing workspaces only at horizontal edges."
            (interactive (list (alist-get (event-basic-type last-command-event)
                                          my/ewm-pane-directions)))
            (if-let* ((pane (window-in-direction direction)))
                (select-window pane)
              (when (memq direction '(left right))
                (my/ewm-cross-workspace (selected-frame) direction))))

          ;; Super+l used to lock the session.
          (keymap-set ewm-mode-map "s-L" (ewm-key #'ewm-lock-session :fullscreen))
          (dolist (binding my/ewm-pane-directions)
            (keymap-set ewm-mode-map (format "s-%c" (car binding))
                        (ewm-key #'my/ewm-focus-pane :repeat :fullscreen)))

          (keymap-set ewm-mode-map "C-s-h" (ewm-key #'ewm-output-focus-left :fullscreen))
          (keymap-set ewm-mode-map "C-s-j" (ewm-key #'ewm-output-focus-down :fullscreen))
          (keymap-set ewm-mode-map "C-s-k" (ewm-key #'ewm-output-focus-up :fullscreen))
          (keymap-set ewm-mode-map "C-s-l" (ewm-key #'ewm-output-focus-right :fullscreen))
          (keymap-set ewm-mode-map "s-O" (ewm-key #'ewm-frame-move-to-next-output))

          (defun my/ewm-frame-new-other-output ()
            "Create and focus a workspace on the next connected monitor."
            (interactive)
            (let* ((outputs (ewm-get-active-outputs))
                   (current (ewm--frame-output (ewm--focused-frame)))
                   (target (or (cadr (member current outputs)) (car outputs))))
              (unless (cdr outputs) (user-error "No other monitor connected"))
              (ewm--create-frame-for-output target (ewm-output-active-frame target)
                                            '((ewm-focus-on-create . t)))))
          (keymap-set ewm-mode-map "s-T" (ewm-key #'my/ewm-frame-new-other-output))

          ;; Unpositioned outputs line up to the right of the laptop, or
          ;; start at the origin with the lid closed. Match the BenQ across ports.
          (setopt ewm-output-config
                  '(("eDP-1" :x 0 :y 0)
                    ("PNP(BNQ) BenQ RD240Q V3R03055019" :width 1920 :height 1200)))

          (setopt ewm-input-config
                  '((keyboard :xkb-layouts "${config.services.xserver.xkb.layout}"
                              :xkb-options "${config.services.xserver.xkb.options}")))

          (module-load "${trim}")
          (defvar my/ewm-overview nil)
          (defvar my/ewm-hidden nil)
          (defvar my/ewm-echo-frame nil)

          (defun my/ewm-pane (w rings)
            (pcase-let ((`(,x ,y ,r ,b) (window-pixel-edges w)))
              (setq r (- r (window-right-divider-width w))
                    b (- b (window-bottom-divider-width w)))
              ;; Wayland clients cover the frame with square corners.
              (vector x y r b
                      (if (or (window-minibuffer-p w)
                              (ewm-surface-buffer-p (window-buffer w)))
                          0 (min 11 (/ (- r x) 2) (/ (- b y) 2)))
                      (cond ((or (not rings) (window-minibuffer-p w)) 0)
                            ((eq w (frame-selected-window (window-frame w))) 2)
                            (t 1)))))

          (defun my/ewm-trim-frame (frame)
            (when (and (eq (window-system frame) 'pgtk)
                       (not (frame-parent frame)))
              ;; Keep an active minibuffer or message, but clear the idle strip.
              (let* ((rings (not (or my/ewm-overview my/ewm-hidden
                                     (frame-parameter frame 'ewm-floating))))
                     (panes (mapcar (lambda (w) (my/ewm-pane w rings))
                                    (window-list frame (eq frame my/ewm-echo-frame)
                                                 (frame-first-window frame))))
                     (border (frame-parameter frame 'internal-border-width)))
                (when (> (aref (car panes) 1) border)
                  (push (vector border border (- (frame-pixel-width frame) border)
                                (aref (car panes) 1) 0 0) panes))
                (ewm-trim-set (string-to-number (frame-parameter frame 'window-id))
                              (vconcat panes)))))

          (defun my/ewm-show-message (text)
            ;; Messages can be drawn immediately, before the next redisplay.
            (when (and (not (string-empty-p text))
                       (not (eq my/ewm-echo-frame (selected-frame))))
              (setq my/ewm-echo-frame (selected-frame))
              (my/ewm-trim-frame my/ewm-echo-frame))
            nil)

          (defun my/ewm-clear-message ()
            (when-let* ((frame my/ewm-echo-frame))
              (setq my/ewm-echo-frame nil)
              (when (frame-live-p frame) (my/ewm-trim-frame frame))))

          (defun my/ewm-style-frame (frame)
            (when (display-graphic-p frame)
              (modify-frame-parameters
               frame '((internal-border-width . 12) (right-divider-width . 12)
                       (bottom-divider-width . 12)))
              (my/ewm-trim-frame frame)))

          (defun my/ewm-update-trim ()
            (mapc #'my/ewm-trim-frame (frame-list)))

          (add-hook 'after-make-frame-functions #'my/ewm-style-frame)
          (add-hook 'window-state-change-functions #'my/ewm-trim-frame)
          (add-hook 'set-message-functions #'my/ewm-show-message 90)
          (add-function :after clear-message-function #'my/ewm-clear-message)
          (add-hook 'ewm-overview-hook
                    (lambda (open) (setq my/ewm-overview open) (my/ewm-update-trim)))
          (add-hook 'ewm-hide-hook
                    (lambda (hidden) (setq my/ewm-hidden hidden) (my/ewm-update-trim))))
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
