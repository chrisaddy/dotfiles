{
  pkgs,
  ...
}:
{
  programs.emacs = {
    enable = true;
    package = pkgs.emacs;
    extraPackages = epkgs: [
      epkgs.general
      epkgs.marginalia
      epkgs.nix-mode
      epkgs.nixfmt
      # ELPA's Org release; newer than the copy bundled with Emacs.
      epkgs.org
      epkgs.evil
      epkgs.evil-org
      epkgs.tokyo-night
      epkgs.undo-tree
      epkgs.undo-fu
      epkgs.vertico
      epkgs.which-key
    ];
  extraConfig = ''
    (menu-bar-mode -1)
    (toggle-scroll-bar -1)
    (tool-bar-mode -1)
    (scroll-bar-mode -1)
    (setq display-line-numbers-type 'relative)
    (global-display-line-numbers-mode 1)
    ;; A terminal sends TAB as C-i, which evil binds to jump-forward by
    ;; default, so Org's TAB folding would never be reached. Must be set
    ;; before evil loads.
    (setq evil-want-C-i-jump nil)
    ;; ~/notes is also the Obsidian vault: Org reads only its .org files and
    ;; the agenda only top-level ones, so the Markdown notes are untouched.
    (setq org-directory "~/notes"
          org-agenda-files (list org-directory)
          org-default-notes-file (expand-file-name "inbox.org" org-directory))
    ;; The global bindings the Org manual recommends.
    (global-set-key (kbd "C-c a") #'org-agenda)
    (global-set-key (kbd "C-c c") #'org-capture)
    (global-set-key (kbd "C-c l") #'org-store-link)
    (add-hook 'org-mode-hook #'evil-org-mode)
    (with-eval-after-load 'org-agenda
      (require 'evil-org-agenda)
      (evil-org-agenda-set-keys))
    (load-theme 'tokyo-night t)
    ;; On terminal frames, let the terminal's own background show through
    ;; instead of the theme's. "unspecified-bg" is Emacs' name for the
    ;; terminal default. These faces are the ones the theme paints with its
    ;; base background; panels like the mode line and region keep theirs.
    ;; Specs in the `user' theme layer over the active theme on every face
    ;; recalculation, and the `(type tty)' condition leaves GUI frames alone.
    ;;
    ;; The theme draws line numbers in #363b54, close to invisible on a dark
    ;; terminal. These use its own dark5 (#737aa2) instead, with the current
    ;; line in its orange as Neovim's tokyonight does. Overriding the palette
    ;; entry rather than the faces would also recolor ANSI black in shells.
    (custom-set-faces
     '(default ((((type tty)) :background "unspecified-bg")))
     '(fringe ((((type tty)) :background "unspecified-bg")))
     '(line-number
       ((((type tty)) :background "unspecified-bg" :foreground "#737aa2")
        (t :foreground "#737aa2")))
     '(line-number-current-line
       ((((type tty)) :background "unspecified-bg" :foreground "#ff9e64")
        (t :foreground "#ff9e64")))
     '(line-number-major-tick ((((type tty)) :background "unspecified-bg")))
     '(line-number-minor-tick ((((type tty)) :background "unspecified-bg"))))

    (evil-mode 1)
    (vertico-mode)
    (marginalia-mode)
    (which-key-mode 1)
    ;(setq which-key-idle-delay 0.1)
    (general-evil-setup)
    (general-create-definer my/leader-keys
     :states '(normal insert visual emacs motion)
     :keymaps 'override
     :prefix "SPC"
     :global-prefix "M-SPC")
    (my/leader-keys
      "b"   '(:ignore t :which-key "buffers")
      "bb"  '(switch-to-buffer :which-key "switch buffers")
      "f"   '(:ignore t :which-key "files")
      "ff"  '(find-file :which-key "find file")
      "o"   '(:ignore t :which-key "org")
      "oa"  '(org-agenda :which-key "org agenda")
      "oc"  '(org-capture :which-key "org capture")
      "otl" '(org-todo-list :which-key "org todo list")
      "SPC" '(execute-extended-command :which-key "M-x"))

    (define-key minibuffer-local-map (kbd "<escape>") #'abort-recursive-edit)
      
  '';
  };

  # The daemon runs as a systemd user service on Linux (started through a login
  # shell, so it sees the Nix profile's PATH) and as a launchd agent on macOS.
  services.emacs.enable = true;

  # Emacs decides a terminal frame's color depth from COLORTERM in the
  # *server's* environment, not the client's, so without this every
  # `emacsclient -nw` frame gets 256 colors and themes come out quantized.
  # Every terminal in use here (WezTerm, Ghostty, tmux with Tc) does 24-bit.
  systemd.user.services.emacs.Service.Environment = [ "COLORTERM=truecolor" ];
  launchd.agents.emacs.config.EnvironmentVariables.COLORTERM = "truecolor";

  # `-c -nw` opens a new terminal frame in the current terminal, like
  # `emacs -nw` would.
  # Aliases only reach interactive shells, so `emacs --batch` in scripts keeps
  # running the real binary.
  home.shellAliases.emacs = "emacsclient -c -nw";
}
