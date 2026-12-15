{
  config,
  lib,
  pkgs,
  ewm,
  ...
}:

let
  hmEmacs = config.home-manager.users.hyperprior.programs.emacs;
  trimPython = pkgs.python3.withPackages (p: [ p.pygobject3 p.pycairo ]);
  trim = pkgs.stdenvNoCC.mkDerivation {
    name = "ewm-trim";
    dontUnpack = true;
    nativeBuildInputs = [ pkgs.gobject-introspection pkgs.wrapGAppsHook3 ];
    buildInputs = [ pkgs.gtk3 pkgs.gtk-layer-shell ];
    installPhase = ''
      mkdir -p $out/bin
      echo '#!${trimPython}/bin/python3' > $out/bin/ewm-trim
      cat ${./ewm-trim.py} >> $out/bin/ewm-trim
      chmod +x $out/bin/ewm-trim
    '';
  };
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

  # Wait for a full hold so overlapping taps still type both characters.
  services.keyd = {
    enable = true;
    keyboards.default.settings.main = lib.mapAttrs (key: modifier: "overloadt(${modifier}, ${key}, 200)") {
      a = "shift";
      s = "alt";
      d = "control";
      f = "meta";
      j = "meta";
      k = "control";
      l = "alt";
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

  # On by default; spelled out because SSH (services.openssh.openFirewall) and
  # Tailscale's UDP port are meant to be the only openings.
  networking.firewall.enable = true;

  # Syncthing (home/programs/syncthing.nix) syncs ~/notes with the other
  # workstations over the tailnet only.
  networking.firewall.interfaces.tailscale0 = {
    allowedTCPPorts = [ 22000 ];
    allowedUDPPorts = [ 22000 ];
  };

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

  systemd.user.services.ewm-wallpaper = {
    description = "EWM wallpaper";
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    after = [ "ewm.service" ];
    serviceConfig.ExecStart = "${pkgs.swaybg}/bin/swaybg -m fill -i ${../../bg/a_motorcycle_parked_outside_a_restaurant.jpg}";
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

          (defun my/ewm-style-frame (frame)
            (when (display-graphic-p frame)
              (modify-frame-parameters
               frame '((internal-border-width . 12) (right-divider-width . 12)
                       (bottom-divider-width . 12) (alpha-background . 88)
                       (borders-respect-alpha-background . t)))
              ;; PGTK paints dividers with the foreground, borders with the background.
              (let ((bg (face-background 'default frame)))
                (set-face-background 'internal-border bg frame)
                (dolist (face '(window-divider window-divider-first-pixel
                                window-divider-last-pixel))
                  (set-face-foreground face bg frame)))))

          ;; EWM places clients inside Emacs' dividers. Send the same split
          ;; edges to the click-through layer only when the layout changes.
          (defvar my/ewm-trim nil)
          (defvar my/ewm-overview nil)
          (defvar my/ewm-hidden nil)
          (defun my/ewm-panes (frame)
            (let ((scale (ewm--frame-scale frame)))
              (vconcat
               (mapcar
                (lambda (w)
                  (pcase-let ((`(,x ,y ,r ,b) (window-pixel-edges w)))
                    (vector (round (/ x scale)) (round (/ y scale))
                            (round (/ (- r (window-right-divider-width w)) scale))
                            (round (/ (- b (window-bottom-divider-width w)) scale))
                            (eq w (frame-selected-window frame)))))
                (window-list frame 'no-minibuf)))))

          (defun my/ewm-update-trim ()
            (when (process-live-p my/ewm-trim)
              (let ((layout
                     (unless (or my/ewm-overview my/ewm-hidden
                                 (frame-parameter (selected-frame) 'ewm-floating))
                       (cl-loop for (output . info) in ewm--output-info
                                for frame = (ewm-output-active-frame output)
                                when frame collect
                                (cons (format "%d,%d" (alist-get 'x info) (alist-get 'y info))
                                      (my/ewm-panes frame))))))
                (unless (equal layout (process-get my/ewm-trim 'layout))
                  (process-put my/ewm-trim 'layout layout)
                  (process-send-string my/ewm-trim (concat (json-encode layout) "\n"))))))

          (defun my/ewm-start-trim ()
            (unless (process-live-p my/ewm-trim)
              (setq my/ewm-trim
                    (make-process :name "ewm-trim" :noquery t :connection-type 'pipe
                                  :command '("${trim}/bin/ewm-trim")
                                  :buffer (get-buffer-create " *ewm-trim*"))))
            (my/ewm-update-trim))

          (add-hook 'after-make-frame-functions #'my/ewm-style-frame)
          (add-hook 'ewm-mode-hook #'my/ewm-start-trim)
          (add-hook 'window-state-change-hook #'my/ewm-update-trim)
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
