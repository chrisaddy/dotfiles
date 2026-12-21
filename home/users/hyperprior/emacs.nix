{
  config,
  pkgs,
  lib,
  gui,
  windowsProfile,
  osConfig ? { },
  ...
}:
let
  # Where Waybar runs (hosts/common/desktops.nix), it shows the current track;
  # elsewhere the mode line does.
  waybarMusic = lib.any (n: osConfig.programs.${n}.enable or false) [ "hyprland" ];

  # Runs only debugpy's adapter. The program itself runs under the project's
  # interpreter (dape's `:python`), which therefore needs no debugpy of its
  # own; this interpreter is not put on PATH.
  debugpyPython = pkgs.python3.withPackages (ps: [ ps.debugpy ]);
  # nixpkgs has no Roc grammar. roc-ts-mode would otherwise compile this
  # repo into ~/.emacs.d at first use.
  rocGrammar = pkgs.tree-sitter.buildGrammar {
    language = "roc";
    version = "0-unstable-dbff3e8";
    src = pkgs.fetchFromGitHub {
      owner = "faldor20";
      repo = "tree-sitter-roc";
      rev = "dbff3e8d78c7c2defd727188466fc91d4ee61ca8";
      hash = "sha256-QKH2vCKsMoJ389sPXB6afrV+h6izqmYstRAFpzlWVR4=";
    };
  };

  # Headless VMs have no Nushell.
  vtermShell = if config.programs.nushell.enable then "nu" else "zsh";

  # org-fc is on neither ELPA nor MELPA. Its indexer runs shell pipelines
  # through GNU find, grep, xargs, gawk and sha1sum. Store paths replace the
  # bare names, so the BSD tools on macOS and the launchd daemon's sparse
  # PATH play no part.
  orgFc =
    epkgs:
    epkgs.trivialBuild rec {
      pname = "org-fc";
      version = "0.10.0";
      src = pkgs.fetchFromGitHub {
        owner = "l3kn";
        repo = "org-fc";
        rev = "v${version}";
        hash = "sha256-YhxNG+IgFYA79h86JnDdjYPHu15yGfAZMLeNnx3Y2WE=";
      };
      postPatch = ''
        # Requires hydra, which is not installed; org-fc-transient is the
        # menu alternative.
        rm org-fc-hydra.el
        substituteInPlace org-fc-awk.el \
          --replace-fail '"find -L' '"${pkgs.findutils}/bin/find -L' \
          --replace-fail '-exec grep' '-exec ${pkgs.gnugrep}/bin/grep' \
          --replace-fail '"gawk "' '"${pkgs.gawk}/bin/gawk "' \
          --replace-fail '"xargs -0 "' '"${pkgs.findutils}/bin/xargs -0 "'
        substituteInPlace org-fc-cache.el \
          --replace-fail '"sha1sum"' '"${pkgs.coreutils}/bin/sha1sum"'
      '';
      # The awk scripts, demo deck and manual are found relative to the
      # loaded Lisp (`org-fc-source-path').
      postInstall = ''
        cp -r awk demo.org docs $out/share/emacs/site-lisp/
      '';
    };
in
{
  programs.emacs = {
    enable = true;
    # WSLg is Wayland: pgtk draws natively there, not blurred through XWayland.
    package = if windowsProfile != null then pkgs.emacs-pgtk else pkgs.emacs;
    extraPackages = epkgs: [
      epkgs.corfu
      epkgs.dape
      epkgs.dirvish
      epkgs.elfeed
      epkgs.empv
      epkgs.envrc
      epkgs.gcmh
      epkgs.general
      epkgs.haskell-mode
      epkgs.ivy
      epkgs.lsp-haskell
      epkgs.lsp-mode
      epkgs.lsp-pyright
      epkgs.magit
      epkgs.marginalia
      # File icons in Dirvish.
      epkgs.nerd-icons
      epkgs.nix-mode
      epkgs.nixfmt
      # ELPA's Org release; newer than the copy bundled with Emacs.
      epkgs.org
      epkgs.evil
      epkgs.evil-collection
      epkgs.nov
      (orgFc epkgs)
      epkgs.org-remark
      epkgs.org-roam
      epkgs.pdf-tools
      epkgs.perspective
      epkgs.projectile
      epkgs.evil-org
      epkgs.tokyo-night
      epkgs.undo-tree
      epkgs.undo-fu
      epkgs.vertico
      epkgs.vterm
      epkgs.which-key
      # lsp-mode expands completions with placeholders (function arguments)
      # through it.
      epkgs.yasnippet
      # Grammars for the built-in *-ts-mode major modes. Emacs would otherwise
      # offer to compile them into ~/.emacs.d at first use.
      (epkgs.treesit-grammars.with-grammars (g: [
        g.tree-sitter-c
        g.tree-sitter-python
        g.tree-sitter-rust
        g.tree-sitter-toml
        rocGrammar
      ]))
      epkgs.roc-ts-mode
    ];
  extraConfig = ''
    ;; Lisp commands (org-fc, projectile, compile) need a POSIX shell.
    ;; Keep the inherited shell for M-x shell: comint can't render Nu's
    ;; terminal control sequences. Vterm can, even on a zsh login.
    (setq explicit-shell-file-name shell-file-name
          shell-file-name "/bin/sh"
          vterm-shell "${config.home.profileDirectory}/bin/${vtermShell}")
    ;; On macOS, the launchd daemon and an Emacs.app opened from the Dock
    ;; start with PATH=/usr/bin:/bin:/usr/sbin:/sbin, so programs from the
    ;; Nix profile (latex and dvipng for org-latex-preview, rg, the LSPs)
    ;; were not found. Put the profiles first, for exec-path and for the
    ;; subprocesses that read PATH. envrc still sets PATH per buffer.
    ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ''
      (let ((dirs '("${config.home.profileDirectory}/bin"
                    "/run/current-system/sw/bin"
                    "/nix/var/nix/profiles/default/bin")))
        (dolist (dir (reverse dirs))
          (setq exec-path (cons dir (delete dir exec-path))))
        (setenv "PATH" (string-join
                        (delete-dups (append dirs (split-string (or (getenv "PATH") "") ":" t)))
                        ":")))
    ''}
    ;; No file~ backups, #file# auto-saves or .#file lock links next to
    ;; the files. Git holds the history, and the stray files got committed.
    (setq make-backup-files nil
          auto-save-default nil
          create-lockfiles nil)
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
    ;; evil-collection supplies evil bindings for other modes (see
    ;; evil-collection-init below). evil's own smaller set for those modes must
    ;; be off before evil loads, or the two collide.
    (setq evil-want-keybinding nil)
    ;; Soft wrap for prose: long lines wrap at word boundaries in the window,
    ;; and the file keeps one line per paragraph. Org truncates by default.
    ;; In those buffers, j/k move by screen line, not by paragraph; this one
    ;; must also be set before evil loads.
    (setq org-startup-truncated nil
          evil-respect-visual-line-mode t)
    (add-hook 'org-mode-hook #'visual-line-mode)
    (add-hook 'markdown-mode-hook #'visual-line-mode)
    ;; ~/notes also holds Markdown notes: Org reads only its .org files and
    ;; the agenda only top-level ones, so the Markdown notes are untouched.
    (setq org-directory "~/notes"
          org-agenda-files (list org-directory)
          org-default-notes-file (expand-file-name "inbox.org" org-directory))
    ;; The global bindings the Org manual recommends.
    (global-set-key (kbd "C-c a") #'org-agenda)
    (global-set-key (kbd "C-c c") #'org-capture)
    (global-set-key (kbd "C-c l") #'org-store-link)
    (add-hook 'org-mode-hook #'evil-org-mode)
    ;; Source blocks that C-c C-c runs. Haskell blocks go to a ghci session
    ;; through haskell-mode's inf-haskell; ghc is in the workstation role.
    (with-eval-after-load 'org
      (org-babel-do-load-languages
       'org-babel-load-languages
       '((emacs-lisp . t)
         (haskell . t))))
    (with-eval-after-load 'org-agenda
      (require 'evil-org-agenda)
      (evil-org-agenda-set-keys))

    ;; Flashcards: any Org heading under ~/notes tagged :fc:. Each card keeps
    ;; its review data in a drawer; the review log sits beside the cards.
    (setq org-fc-directories (list org-directory)
          org-fc-review-history-file
          (expand-file-name "org-fc-reviews.tsv" org-directory))
    ;; trivialBuild generates no autoloads; these are the leader-key entries.
    (dolist (cmd '(org-fc-dashboard org-fc-review org-fc-type-cloze-init
                   org-fc-type-double-init org-fc-type-normal-init
                   org-fc-update))
      (autoload cmd "org-fc" nil t))
    (with-eval-after-load 'org-fc
      ;; While a card is up, its keys (RET flip; a/h/g/e rate; s suspend;
      ;; p edit; q quit) take precedence over evil's normal state.
      (evil-make-overriding-map org-fc-review-flip-mode-map 'normal)
      (evil-make-overriding-map org-fc-review-rate-mode-map 'normal)
      (add-hook 'org-fc-review-flip-mode-hook #'evil-normalize-keymaps)
      (add-hook 'org-fc-review-rate-mode-hook #'evil-normalize-keymaps)
      (evil-set-initial-state 'org-fc-dashboard-mode 'emacs))

    ;;; Zettelkasten: org-roam over all of ~/notes.
    ;; Any Org file or heading with an :ID: is a node, so an existing note
    ;; joins by getting an ID (org-id-get-create). New nodes land at the top
    ;; of ~/notes, dailies in ~/notes/daily. The SQLite database is only an
    ;; index of the files: it stays local and is never synced, because
    ;; Syncthing copying a live database between machines corrupts it or
    ;; forks it into conflict copies. Each machine builds its own from the
    ;; synced files.
    (setq org-roam-directory org-directory
          org-roam-db-location (locate-user-emacs-file "org-roam.db")
          org-roam-dailies-directory "daily/"
          ;; .stversions holds Syncthing's old copies, whose IDs would
          ;; duplicate the live notes; data/ is org-attach's (the default).
          org-roam-file-exclude-regexp '("data/" "\\.stversions/"))
    (with-eval-after-load 'org-roam
      ;; Updates the database on every save in this Emacs.
      (org-roam-db-autosync-mode 1)
      ;; Notes saved on another machine arrive while the daemon runs, and
      ;; autosync does not see them. Re-index (only changed files are
      ;; re-read) before every node prompt, so find and insert offer them.
      (advice-add 'org-roam-node-read :before
                  (lambda (&rest _) (org-roam-db-sync))))

    ;;; Reading: PDFs (pdf-tools) and EPUBs (nov).
    ;; A PDF page is drawn as an image, so it needs a graphical frame
    ;; (`emacsclient -c`); terminal frames cannot show it. EPUBs are text
    ;; and work in either.
    (pdf-loader-install)
    (add-to-list 'auto-mode-alist '("\\.epub\\'" . nov-mode))
    (setq-default pdf-view-display-size 'fit-page)
    (setq nov-text-width 80)
    ;; A terminal frame cannot draw page images, so it shows a PDF's raw
    ;; bytes. A PDF opened in one moves to a new graphical frame (on macOS,
    ;; or on Linux when the daemon has a DISPLAY), and the terminal window
    ;; goes back to the buffer it showed before.
    (defun my/graphical-display ()
      "Display for a new graphical frame, or nil when there is none."
      (if (featurep 'ns-win) "ns" (getenv "DISPLAY")))
    (defun my/pdf-show-in-graphical-frame (buffer display)
      "Show BUFFER in a new frame on DISPLAY, off any terminal windows."
      (when (buffer-live-p buffer)
        (dolist (window (get-buffer-window-list buffer nil t))
          (unless (display-graphic-p (window-frame window))
            (with-selected-window window (switch-to-prev-buffer))))
        (select-frame-set-input-focus (make-frame-on-display display))
        (switch-to-buffer buffer)))
    (defun my/pdf-leave-terminal-frame ()
      (unless (display-graphic-p)
        (if-let* ((display (my/graphical-display)))
            ;; The hook runs inside find-file, before the buffer is shown.
            (run-at-time 0 nil #'my/pdf-show-in-graphical-frame
                         (current-buffer) display)
          (message "PDF pages need a graphical frame (emacsclient -c)"))))
    (add-hook 'pdf-view-mode-hook #'my/pdf-leave-terminal-frame)
    ;; Keep the full window width for readers and terminals.
    (dolist (hook '(pdf-view-mode-hook nov-mode-hook vterm-mode-hook))
      (add-hook hook (lambda () (display-line-numbers-mode -1))))
    ;; save-place returns a reopened text file to its last position.
    (save-place-mode 1)
    ;; Bookmarks record the exact page or position in either reader. They are
    ;; written on every change, because the daemon seldom exits cleanly.
    (setq bookmark-save-flag 1)
    ;; Reading positions of the books under ~/notes are kept in
    ;; ~/notes/.reading, one small file per book, named after the book's path
    ;; under ~/notes. Syncthing carries them to the other workstations.
    ;; save-place (with saveplace-pdf-view) and nov's own record cannot: they
    ;; live outside ~/notes, are keyed by absolute paths that differ per
    ;; machine, and each machine would overwrite the whole shared list.
    ;; saveplace-pdf-view is not loaded: it went to its own page after this
    ;; restore, so the synced page lost.
    ;;
    ;; - Opening a book goes to the position in its file.
    ;; - A PDF page turn writes the file at once.
    ;; - Every 10 s of idle time, each open book is synced: if it has not
    ;;   moved since the last read or write and the file holds another
    ;;   position (another machine wrote it), the book goes there.
    ;;   Otherwise a moved book writes its position.
    (defvar my/reading-dir (expand-file-name ".reading" org-directory))
    (defvar-local my/reading-saved nil
      "The position last written to or read from this book's file.")
    (defvar-local my/reading-pending nil
      "A PDF position to go to once the buffer is shown in a window.")
    (defun my/reading-file ()
      "The position file of the current book, or nil outside ~/notes."
      (when-let* ((file buffer-file-name)
                  ((file-in-directory-p file org-directory)))
        (expand-file-name (concat (file-relative-name file org-directory) ".eld")
                          my/reading-dir)))
    (defun my/reading-position ()
      "The position in the current PDF or EPUB buffer, or nil."
      (let ((window (get-buffer-window nil t)))
        (pcase major-mode
          ('pdf-view-mode
           ;; A PDF page belongs to a window; without one there is no page.
           ;; This is what the pdf-view-current-page macro expands to. The
           ;; macro itself cannot be used: this file is byte-compiled before
           ;; pdf-tools loads, so the call would compile as a function call.
           (when window (list :page (image-mode-window-get 'page window))))
          ('nov-mode
           (when (integerp nov-documents-index)
             (list :index nov-documents-index
                   :point (if window (window-point window) (point))))))))
    (defun my/reading-read ()
      "The position in the current book's file, or nil."
      (when-let* ((file (my/reading-file))
                  ((file-readable-p file)))
        (ignore-errors
          (with-temp-buffer
            (insert-file-contents file)
            (read (current-buffer))))))
    (defun my/reading-write (position)
      (when-let* ((file (my/reading-file)))
        (make-directory (file-name-directory file) t)
        (let ((print-length nil) (print-level nil))
          (write-region (prin1-to-string position) nil file nil 'silent))
        (setq my/reading-saved position)))
    (defun my/reading-goto (position)
      "Go to POSITION in the current book."
      (setq my/reading-saved position)
      (pcase major-mode
        ('pdf-view-mode
         (if-let* ((window (get-buffer-window nil t)))
             (with-selected-window window
               (pdf-view-goto-page (plist-get position :page) window))
           ;; Just opened: no window yet. my/reading-apply-pending goes
           ;; there when the buffer is shown.
           (setq my/reading-pending position)))
        ('nov-mode
         (unless (eql (plist-get position :index) nov-documents-index)
           (nov-goto-document (min (plist-get position :index)
                                   (1- (length nov-documents)))))
         (let ((point (min (plist-get position :point) (point-max))))
           (goto-char point)
           (dolist (window (get-buffer-window-list nil nil t))
             (set-window-point window point))))))
    (defun my/reading-apply-pending (frame)
      (dolist (window (window-list frame 'no-minibuf))
        (with-current-buffer (window-buffer window)
          (when-let* ((position my/reading-pending))
            (setq my/reading-pending nil)
            (ignore-errors
              (with-selected-window window
                (pdf-view-goto-page (plist-get position :page) window)))))))
    (defun my/reading-save (&optional buffer)
      "Write the position of BUFFER (default: current) if it moved."
      (with-current-buffer (or buffer (current-buffer))
        (when-let* (((not my/reading-pending))
                    (position (my/reading-position))
                    ((not (equal position my/reading-saved))))
          (my/reading-write position))))
    (defun my/reading-save-all ()
      (dolist (buffer (buffer-list))
        (ignore-errors (my/reading-save buffer))))
    (defun my/reading-sync (buffer)
      "Take a newer position of BUFFER from another machine, else write it."
      (with-current-buffer buffer
        (when-let* (((not my/reading-pending))
                    (position (my/reading-position)))
          (let ((disk (my/reading-read)))
            (if (and disk
                     (equal position my/reading-saved)
                     (not (equal disk my/reading-saved)))
                (my/reading-goto disk)
              (my/reading-save))))))
    (defun my/reading-sync-all ()
      (dolist (buffer (buffer-list))
        (ignore-errors (my/reading-sync buffer))))
    (defun my/reading-restore ()
      "Go to the position saved for this book, on this or another machine."
      (interactive)
      (when-let* ((position (my/reading-read)))
        (my/reading-goto position)))
    (add-hook 'find-file-hook #'my/reading-restore 90)
    (add-hook 'window-buffer-change-functions #'my/reading-apply-pending)
    (add-hook 'pdf-view-after-change-page-hook #'my/reading-save)
    (add-hook 'kill-buffer-hook #'my/reading-save)
    (add-hook 'kill-emacs-hook #'my/reading-save-all)
    (run-with-idle-timer 10 t #'my/reading-sync-all)
    ;; PDF highlights are annotations stored in the PDF itself, kept when
    ;; the buffer is saved. EPUB highlights and their notes go through
    ;; org-remark into ~/notes/marginalia.org and are redrawn when the book
    ;; is reopened.
    (setq org-remark-notes-file-name
          (expand-file-name "marginalia.org" org-directory))
    (org-remark-global-tracking-mode 1)
    (with-eval-after-load 'nov (org-remark-nov-mode 1))
    (defun my/highlight ()
      "Highlight the selection: a PDF annotation, else an org-remark mark."
      (interactive)
      (call-interactively
       (if (derived-mode-p 'pdf-view-mode)
           #'pdf-annot-add-highlight-markup-annotation
         #'org-remark-mark)))

    ;;; Files: Dirvish takes over Dired everywhere (directories opened with
    ;; find-file, dired-jump, projectile). Its buffers are still dired-mode,
    ;; so Dired commands and evil-collection's Dired keys keep working.
    ;; GNU ls, because macOS's BSD ls has none of these long options.
    (setq insert-directory-program "${pkgs.coreutils}/bin/ls"
          dired-listing-switches
          "-l --almost-all --human-readable --group-directories-first --no-group")
    (setq dirvish-attributes
          '(nerd-icons subtree-state collapse vc-state file-size)
          ;; Read when dirvish-quick-access loads, so it must be set first.
          dirvish-quick-access-entries
          '(("h" "~/" "home")
            ("d" "~/Downloads/" "downloads")
            ("n" "~/notes/" "notes")
            ("p" "~/projects/" "projects")
            ("D" "~/dotfiles/" "dotfiles")))
    ${lib.optionalString gui ''
      ;; Preview thumbnails are images, which only graphical frames draw.
      (setq dirvish-vipsthumbnail-program "${pkgs.vips}/bin/vipsthumbnail"
            dirvish-ffmpegthumbnailer-program
            "${pkgs.ffmpegthumbnailer}/bin/ffmpegthumbnailer"
            dirvish-epub-thumbnailer-program
            "${pkgs.epub-thumbnailer}/bin/epub-thumbnailer"
            dirvish-mediainfo-program "${pkgs.mediainfo}/bin/mediainfo"
            dirvish-magick-program "${pkgs.imagemagick}/bin/magick"
            dirvish-pdfinfo-program "${pkgs.poppler-utils}/bin/pdfinfo"
            dirvish-pdftoppm-program "${pkgs.poppler-utils}/bin/pdftoppm"
            dirvish-7z-program "${pkgs._7zz}/bin/7zz")
    ''}
    (dirvish-override-dired-mode 1)
    ;; The override mode loads dirvish at once, before evil. evil-define-key*
    ;; is the function form: the macro would compile to a plain call.
    (with-eval-after-load 'dirvish
      (with-eval-after-load 'evil
        (evil-define-key* 'normal dirvish-mode-map
          (kbd "q") #'dirvish-quit
          (kbd "TAB") #'dirvish-subtree-toggle
          (kbd "?") #'dirvish-dispatch
          (kbd "a") #'dirvish-quick-access
          (kbd "f") #'dirvish-file-info-menu
          (kbd "s") #'dirvish-quicksort
          (kbd "N") #'dirvish-narrow
          (kbd "M-t") #'dirvish-layout-toggle
          ;; Like oil in Neovim: M-o climbs one directory.
          (kbd "M-o") #'dired-up-directory)))
    ;; M-o in a file opens Dirvish on its directory, point on the file.
    (with-eval-after-load 'evil
      (define-key evil-normal-state-map (kbd "M-o") #'dired-jump))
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
    ;; buff-menu, dired, ibuffer and info replace evil's own bindings for
    ;; those modes, which evil-want-keybinding turned off. Without them, Dired
    ;; keys such as d and i run evil's editing commands on the read-only
    ;; listing. In Dired, i (or C-x C-q) switches to wdired for renaming.
    (evil-collection-init
     '(bookmark buff-menu dired ibuffer info magit nov pdf vterm wdired))
    ;; Elfeed buffers start in Emacs state, so elfeed's own keys work
    ;; (RET show, b browser, g refresh, s filter, r/u read state). In normal
    ;; state, evil's motions take RET and b.
    (dolist (mode '(elfeed-search-mode elfeed-show-mode))
      (evil-set-initial-state mode 'emacs))
    (vertico-mode)
    (marginalia-mode)
    (which-key-mode 1)
    ;; A project is its VCS root. projectile-mode also registers every repo
    ;; directly under ~/projects as a known project when it starts.
    (setq projectile-project-search-path '(("~/projects/" . 1)))
    (projectile-mode 1)

    ;; Project roots double as workspace names: two checkouts with the same
    ;; basename stay separate, even after changing directory in a terminal.
    (require 'perspective)
    (setq persp-suppress-no-prefix-key-warning t
          persp-modestring-short t
          persp-sort 'oldest)
    (persp-mode 1)
    ;; Closing a client frame must not kill the daemon's live shells.
    (when (daemonp) (remove-hook 'delete-frame-functions #'persp-delete-frame))

    (defun my/switch-project-space ()
      (let* ((root (expand-file-name default-directory))
             (name (abbreviate-file-name (directory-file-name root)))
             (new (not (gethash name (perspectives-hash)))))
        ;; Projectile calls its action in a temporary buffer. Capture point
        ;; and the outgoing layout in the real selected buffer instead.
        (set-buffer (window-buffer))
        (persp-switch name)
        (when new
          (setq default-directory (file-name-as-directory root))
          (dired root))))
    (setq projectile-current-project-on-switch 'move-to-end
          projectile-switch-project-action #'my/switch-project-space)

    (defun my/workspace-root ()
      (let ((name (persp-current-name)))
        (if (file-name-absolute-p name)
            (file-name-as-directory (expand-file-name name))
          (projectile-project-root))))

    (defun my/close-project-space ()
      (interactive)
      (let ((name (persp-current-name)))
        (when (yes-or-no-p (format "Close %s and kill its unshared buffers? " name))
          (persp-kill name))))

    (defun my/visit-workspace-buffer ()
      "Visit a buffer in its workspace instead of importing it here."
      (interactive)
      (if (get-text-property (point) 'ibuffer-filter-group-name)
          (ibuffer-toggle-filter-group)
        (let* ((buf (ibuffer-current-buffer t))
               (name (car (persp-ibuffer-name buf))))
          (quit-window)
          (when (and (gethash name (perspectives-hash))
                     (not (persp-is-current-buffer buf)))
            (persp-switch name))
          (if-let* ((window (get-buffer-window buf)))
              (select-window window)
            (switch-to-buffer buf)))))

    (defun my/workspace-buffers ()
      "Show collapsible groups of buffers by perspective."
      (interactive)
      (let ((ibuffer-show-empty-filter-groups nil))
        (ibuffer nil "*Workspaces*" nil nil nil
                 (mapcar (lambda (name) (list name (list 'persp-name name)))
                         (persp-names))))
      (evil-local-set-key 'normal (kbd "RET") #'my/visit-workspace-buffer))

    (defun my/workspace-buffer-skip (window buffer _bury-or-kill)
      (not (memq buffer (persp-buffers (persp-curr (window-frame window))))))
    (setq switch-to-prev-buffer-skip #'my/workspace-buffer-skip)

    ;; Use Ivy for these pickers only; Vertico still handles completing-read.
    (require 'ivy)
    (add-to-list 'ivy-re-builders-alist '(ivy-switch-buffer . ivy--regex-fuzzy))
    (keymap-global-set "C-x b" #'persp-ivy-switch-buffer)
    (keymap-set projectile-command-map "b" #'persp-ivy-switch-buffer)

    (defun my/find-project-file (&optional directory)
      "Fuzzy-find a file in the project or current directory.
    With a prefix argument, choose DIRECTORY instead."
      (interactive (list (when current-prefix-arg
                           (read-directory-name "Search directory: " nil nil t))))
      (let* ((root (unless directory (my/workspace-root)))
             (default-directory (or directory root default-directory)))
        (ivy-read "Find file: "
                  (if root
                      (projectile-current-project-files)
                    (process-lines "${pkgs.fd}/bin/fd" "--type" "f" "--color" "never"))
                  :re-builder #'ivy--regex-fuzzy
                  :require-match t
                  :action #'find-file)))

    (defun my/project-vterm (&optional new)
      "Reuse this workspace's shell, or start one in its project root."
      (interactive "P")
      (if-let* ((shell (unless new
                         (cl-find-if (lambda (buf)
                                       (and (buffer-live-p buf)
                                            (with-current-buffer buf
                                              (and (derived-mode-p 'vterm-mode)
                                                   (get-buffer-process buf)))))
                                     (persp-current-buffers) :from-end t))))
          (switch-to-buffer shell)
        (let ((default-directory (or (my/workspace-root) default-directory)))
          (vterm (format "*vterm %s*" (persp-current-name))))))

    (defun my/new-vterm ()
      "Start another terminal without reusing an existing shell."
      (interactive)
      (my/project-vterm t))

    ;(setq which-key-idle-delay 0.1)
    (general-evil-setup)
    (general-create-definer my/leader-keys
     :states '(normal insert visual emacs motion)
     :keymaps 'override
     :prefix "SPC"
     :global-prefix "M-SPC")
    (my/leader-keys
      "b"   '(:ignore t :which-key "buffers")
      "bb"  '(persp-ivy-switch-buffer :which-key "workspace buffers")
      "bm"  '(my/workspace-buffers :which-key "buffers by workspace")
      "bk"  '(kill-buffer :which-key "kill buffer")
      "TAB"     '(:ignore t :which-key "project spaces")
      "TAB TAB" '(projectile-switch-project :which-key "switch project")
      "TAB h"   '(previous-buffer :which-key "previous buffer")
      "TAB l"   '(next-buffer :which-key "next buffer")
      "TAB j"   '(persp-next :which-key "next workspace")
      "TAB k"   '(persp-prev :which-key "previous workspace")
      "TAB d"   '(my/close-project-space :which-key "close workspace")
      "f"   '(:ignore t :which-key "files")
      "ff"  '(find-file :which-key "find file")
      "fs"  '(my/find-project-file :which-key "fuzzy find file")
      "fd"  '(dirvish :which-key "file manager")
      "ft"  '(dirvish-side :which-key "file tree")
      "m"   '(:ignore t :which-key "music")
      "mp"  '(empv-play-audio :which-key "play music")
      "my"  '(empv-youtube :which-key "play youtube")
      "p"   '(:keymap projectile-command-map :package projectile :which-key "projects")
      "o"   '(:ignore t :which-key "org")
      "oa"  '(org-agenda :which-key "org agenda")
      "oc"  '(org-capture :which-key "org capture")
      "on"  '(:ignore t :which-key "roam notes")
      "onb" '(org-roam-buffer-toggle :which-key "backlinks")
      "onc" '(org-roam-capture :which-key "capture to node")
      "onf" '(org-roam-node-find :which-key "find or create node")
      "oni" '(org-roam-node-insert :which-key "insert link")
      "onI" '(org-id-get-create :which-key "make heading a node")
      "ont" '(org-roam-dailies-goto-today :which-key "today's daily")
      "of"  '(:ignore t :which-key "flashcards")
      "ofb" '(org-fc-type-double-init :which-key "new two-way card")
      "ofc" '(org-fc-type-cloze-init :which-key "new cloze card")
      "ofd" '(org-fc-dashboard :which-key "dashboard")
      "ofn" '(org-fc-type-normal-init :which-key "new card")
      "ofr" '(org-fc-review :which-key "review")
      "ofu" '(org-fc-update :which-key "update card")
      "r"   '(:ignore t :which-key "reading")
      "ra"  '(pdf-annot-list-annotations :which-key "PDF annotations")
      "rb"  '(bookmark-set :which-key "bookmark here")
      "rB"  '(list-bookmarks :which-key "list bookmarks")
      "rh"  '(my/highlight :which-key "highlight")
      "rj"  '(bookmark-jump :which-key "jump to bookmark")
      "rn"  '(org-remark-open :which-key "highlight notes")
      "rr"  '(my/reading-restore :which-key "resume from other machine")
      "c"   '(:ignore t :which-key "code")
      "ca"  '(lsp-execute-code-action :which-key "code action")
      "cc"  '(project-compile :which-key "compile project")
      "cd"  '(flymake-show-buffer-diagnostics :which-key "buffer diagnostics")
      "cD"  '(flymake-show-project-diagnostics :which-key "project diagnostics")
      "cf"  '(my/format-buffer :which-key "format buffer")
      "ch"  '(lsp-describe-thing-at-point :which-key "documentation")
      "ci"  '(lsp-find-implementation :which-key "implementations")
      "cl"  '(lsp-workspace-restart :which-key "restart server")
      "co"  '(lsp-organize-imports :which-key "organize imports")
      "cr"  '(lsp-rename :which-key "rename")
      "cR"  '(lsp-find-references :which-key "references")
      "cs"  '(xref-find-apropos :which-key "workspace symbols")
      "ct"  '(lsp-find-type-definition :which-key "type definition")
      "cx"  '(lsp-rust-analyzer-run :which-key "run (rust)")
      "d"   '(:ignore t :which-key "debug")
      "dd"  '(dape :which-key "start")
      "db"  '(dape-breakpoint-toggle :which-key "toggle breakpoint")
      "dB"  '(dape-breakpoint-remove-all :which-key "clear breakpoints")
      "dc"  '(dape-continue :which-key "continue")
      "de"  '(dape-evaluate-expression :which-key "evaluate")
      "di"  '(dape-step-in :which-key "step in")
      "dn"  '(dape-next :which-key "step over")
      "do"  '(dape-step-out :which-key "step out")
      "dq"  '(dape-quit :which-key "quit")
      "dr"  '(dape-restart :which-key "restart")
      "dw"  '(dape-watch-dwim :which-key "watch")
      "s"   '(:ignore t :which-key "perspective")
      "ss"   '(persp-switch :which-key "perspective switch")
      "sw"   '(persp-state-save :which-key "perspective state save")
      "t"   '(my/project-vterm :which-key "project terminal")
      "T"   '(my/new-vterm :which-key "new terminal")
      "SPC" '(execute-extended-command :which-key "M-x")
      "w"   '(:ignore t :which-key "windows")
      "wh"  '(windmove-left :which-key "focus window left")
      "wj"  '(windmove-down :which-key "focus window down")
      "wk"  '(windmove-up :which-key "focus window up")
      "wl"  '(windmove-right :which-key "focus window right")
      "wn"  '(split-window-below :which-key "split window down")
      "w/"  '(split-window-right :which-key "split window right")
    )

    (define-key minibuffer-local-map (kbd "<escape>") #'abort-recursive-edit)

    ;; ESC ESC acts as C-g C-g. The first ESC keeps its evil meaning (leave
    ;; insert state, abort the minibuffer); a second ESC right after it runs
    ;; whatever C-g is bound to there instead of its own binding. Lone ESC
    ;; stays instant, which a two-key binding or key translation would not
    ;; allow: Emacs would wait for the second key. On terminals evil already
    ;; turns a lone ESC byte into <escape>, so this works in -nw frames too.
    (defvar my/escape-pending nil
      "Non-nil when the previous command was invoked by a lone <escape>.")
    (defun my/escape-escape-quit ()
      (let ((esc (equal (this-command-keys-vector) [escape])))
        (when (and esc my/escape-pending)
          (setq this-command (or (key-binding (kbd "C-g")) #'keyboard-quit)
                esc nil))
        (setq my/escape-pending esc)))
    (add-hook 'pre-command-hook #'my/escape-escape-quit)

    ;;; IDE: Rust, Python, C, Haskell and Bend 2.
    ;; Servers come from PATH, so a project's direnv (envrc below) can
    ;; swap in its own toolchain: rust-analyzer, basedpyright and ruff,
    ;; clangd, haskell-language-server-wrapper, bolt.

    ;; LSP traffic is bulky JSON; the default makes Emacs read it in small
    ;; chunks.
    (setq read-process-output-max (* 1024 1024))
    ;; early-init.el turns GC off for startup. gcmh takes over from there:
    ;; a high threshold while you work, and a collection once Emacs is idle,
    ;; so pauses land when nothing is happening. The cap bounds a pause in
    ;; the rare case a collection runs mid-work.
    (setq gcmh-high-cons-threshold (* 128 1024 1024)
          gcmh-idle-delay 'auto)
    (add-hook 'emacs-startup-hook #'gcmh-mode)

    (setopt treesit-enabled-modes '(c-ts-mode python-ts-mode rust-ts-mode toml-ts-mode)
            treesit-auto-install-grammar 'never)
    (setq treesit-font-lock-level 4)

    ;; Completion popups. Emacs 31 draws child frames on terminals too, so
    ;; Corfu works in `emacsclient -nw'.
    (setq corfu-auto t
          corfu-auto-delay 0.2
          corfu-auto-prefix 2
          corfu-cycle t)
    (global-corfu-mode)
    (corfu-popupinfo-mode)

    ;; Diagnostics go through Flymake and print at the end of the line.
    ;; Emacs 31 runs a Flymake backend only in `trusted-content' unless the
    ;; backend is marked safe. lsp-mode's only relays what the already
    ;; running server published, so without this every LSP buffer would
    ;; lose its diagnostics.
    (put 'lsp-diagnostics--flymake-backend 'flymake-always-safe t)
    (defun my/lsp-diagnostics-only ()
      "Make the server the buffer's only Flymake source.
    The modes' own backends (rust-ts-flymake, python-flymake, the legacy
    flymake-proc) repeat what it reports, and Emacs 31 disables each one
    outside `trusted-content' with a warning."
      (when lsp-diagnostics-mode
        (setq-local flymake-diagnostic-functions '(lsp-diagnostics--flymake-backend))))
    (add-hook 'lsp-diagnostics-mode-hook #'my/lsp-diagnostics-only)
    (setq flymake-show-diagnostics-at-end-of-line 'short)
    (general-define-key
     :states 'normal
     "]d" #'flymake-goto-next-error
     "[d" #'flymake-goto-prev-error)

    ;; Definitions and references are picked in the minibuffer (Vertico).
    ;; Evil's gd already goes through xref, which lsp-mode serves.
    (setq xref-show-xrefs-function #'xref-show-definitions-completing-read
          xref-show-definitions-function #'xref-show-definitions-completing-read)

    (setq lsp-completion-provider :none ; Corfu reads lsp-mode's capf
          lsp-diagnostics-provider :flymake
          lsp-enable-suggest-server-download nil
          lsp-auto-guess-root t
          lsp-inlay-hint-enable t
          lsp-idle-delay 0.3
          lsp-keep-workspace-alive nil)

    (defun my/lsp-buffer-setup ()
      "K shows the server's documentation for the thing at point."
      (setq-local evil-lookup-func #'lsp-describe-thing-at-point))
    (add-hook 'lsp-mode-hook #'my/lsp-buffer-setup)

    (defun my/lsp-format-before-save ()
      (when (and (bound-and-true-p lsp-mode)
                 (lsp-feature? "textDocument/formatting"))
        (lsp-format-buffer)))
    (defun my/format-on-save ()
      (add-hook 'before-save-hook #'my/lsp-format-before-save nil t))

    (defun my/format-buffer ()
      "Format with the buffer's formatter: bolt for Bend, else the server."
      (interactive)
      (cond ((derived-mode-p 'bend-mode) (my/bend-format-buffer))
            ((bound-and-true-p lsp-mode) (lsp-format-buffer))
            ((and (eglot-managed-p)
                  (eglot-server-capable :documentFormattingProvider))
             (eglot-format-buffer))
            (t (indent-region (point-min) (point-max)))))

    ;; Rust: rust-analyzer, clippy on save, rustfmt on save.
    (setq lsp-rust-analyzer-cargo-watch-command "clippy"
          lsp-rust-analyzer-display-chaining-hints t
          lsp-rust-analyzer-display-parameter-hints t
          lsp-rust-analyzer-display-closure-return-type-hints t
          lsp-rust-analyzer-display-lifetime-elision-hints-enable "skip_trivial")
    (add-hook 'rust-ts-mode-hook #'lsp-deferred)
    (add-hook 'rust-ts-mode-hook #'my/format-on-save)

    ;; Python: basedpyright for types, ruff (an add-on server) for lint,
    ;; imports and formatting on save. lsp-pyright finds .venv/venv itself.
    (setq lsp-pyright-langserver-command "basedpyright")
    (add-hook 'python-base-mode-hook #'lsp-deferred)
    (add-hook 'python-base-mode-hook #'my/format-on-save)

    ;; C: clangd reads compile_commands.json (`bear -- make`, or CMake's
    ;; CMAKE_EXPORT_COMPILE_COMMANDS). Formatting is on demand only: with no
    ;; .clang-format, clangd's LLVM style would rewrite whole files.
    (setq lsp-clients-clangd-args '("--background-index" "--clang-tidy"
                                    "--header-insertion=never"
                                    "--header-insertion-decorators=0"))
    (add-hook 'c-ts-mode-hook #'lsp-deferred)

    ;; Haskell: haskell-language-server-wrapper picks the server build for
    ;; the project's GHC. interactive-haskell-mode adds the cabal REPL
    ;; (C-c C-l loads the file).
    (add-hook 'haskell-mode-hook #'lsp-deferred)
    (add-hook 'haskell-literate-mode-hook #'lsp-deferred)
    (add-hook 'haskell-mode-hook #'interactive-haskell-mode)

    (with-eval-after-load 'lsp-mode
      (require 'lsp-pyright)
      (require 'lsp-haskell)
      ;; bolt (home/programs/bend.nix) serves Bend 2: the checker's errors,
      ;; lints, hover, definitions, references, rename, completion and
      ;; semantic tokens.
      (add-to-list 'lsp-language-id-configuration '(bend-mode . "bend"))
      (lsp-register-client
       (make-lsp-client :new-connection (lsp-stdio-connection '("bolt" "lsp"))
                        :activation-fn (lsp-activate-on "bend")
                        :server-id 'bolt)))

    ;; Bend 2. Nothing ships an Emacs mode, so this is a small one: the
    ;; comment syntax and highlighting of bolt's VS Code grammar, and
    ;; Python-style indentation (a line ending in a colon opens a block;
    ;; TAB again dedents a level). bolt's semantic tokens refine the colors.
    (defvar bend-indent-offset 2)

    (defvar bend-mode-syntax-table
      (let ((st (make-syntax-table)))
        (modify-syntax-entry ?# "<" st)
        (modify-syntax-entry ?\n ">" st)
        (modify-syntax-entry ?\" "\"" st)
        (modify-syntax-entry ?' "." st)
        (modify-syntax-entry ?_ "_" st)
        (modify-syntax-entry ?. "_" st)
        st))

    (defconst bend-font-lock-keywords
      `(("^\\s-*\\(import\\)\\s-+\\(\\S-+\\)\\(?:\\s-+\\(as\\)\\s-+\\([[:alpha:]_][[:alnum:]_.]*\\)\\)?"
         (1 font-lock-keyword-face) (2 font-lock-constant-face)
         (3 font-lock-keyword-face nil t) (4 font-lock-type-face nil t))
        ("^\\s-*\\(?:\\(@unsafe\\)\\s-+\\)?\\(def\\|law\\)\\s-+\\([[:alpha:]_][[:alnum:]_.]*\\)"
         (1 font-lock-preprocessor-face nil t) (2 font-lock-keyword-face)
         (3 font-lock-function-name-face))
        ("^\\s-*\\(type\\)\\s-+\\([[:alpha:]_][[:alnum:]_.]*\\)"
         (1 font-lock-keyword-face) (2 font-lock-type-face))
        ("'\\(?:\\\\.\\|[^'\\\\]\\)'" . font-lock-string-face)
        (,(regexp-opt '("match" "case" "do" "return" "for" "exs" "where" "is" "as") 'symbols)
         . font-lock-keyword-face)
        (,(regexp-opt '("Type" "Data" "Kind" "Quant") 'symbols) . font-lock-builtin-face)
        ("&[012]\\_>" . font-lock-builtin-face)
        ("\\?[[:alpha:]_][[:alnum:]_]*" . font-lock-warning-face)
        ;; Faces newer than font-lock's face variables are quoted.
        ("\\_<[0-9]+\\(?:\\.[0-9]+\\)?n?\\_>" . 'font-lock-number-face)
        ("\\_<\\(\\(?:[[:upper:]][[:alnum:]_]*\\.\\)*[[:upper:]][[:alnum:]_]*\\)\\s-*{"
         1 font-lock-constant-face)
        ("\\_<\\([[:alpha:]_][[:alnum:]_.]*!?\\)\\s-*("
         1 'font-lock-function-call-face)
        ("\\_<[[:upper:]][[:alnum:]_]*\\_>" . font-lock-type-face)))

    (defun bend--line-opens-block-p ()
      "Non-nil if this line's code, before any comment, ends in a colon."
      (save-excursion
        (end-of-line)
        (let ((ppss (syntax-ppss)))
          (when (nth 4 ppss) (goto-char (nth 8 ppss))))
        (skip-chars-backward " \t")
        (eq (char-before) ?:)))

    (defun bend-indent-line ()
      "Indent like the previous code line, one level deeper after a colon.
    Repeating TAB dedents one level at a time."
      (let* ((target (save-excursion
                       (beginning-of-line)
                       (if (re-search-backward "^[ \t]*[^ \t\n#]" nil t)
                           (+ (current-indentation)
                              (if (bend--line-opens-block-p) bend-indent-offset 0))
                         0)))
             (current (current-indentation))
             (column (if (and (eq this-command 'indent-for-tab-command)
                              (eq last-command 'indent-for-tab-command)
                              (> current 0))
                         (max 0 (- current bend-indent-offset))
                       target)))
        (if (<= (current-column) current)
            (indent-line-to column)
          (save-excursion (indent-line-to column)))))

    (define-derived-mode bend-mode prog-mode "Bend"
      "Major mode for Bend 2."
      :syntax-table bend-mode-syntax-table
      (setq-local comment-start "# "
                  comment-start-skip "#+\\s-*"
                  font-lock-defaults '(bend-font-lock-keywords)
                  indent-line-function #'bend-indent-line
                  indent-tabs-mode nil
                  tab-width bend-indent-offset
                  ;; Indentation is meaningful; never reindent on RET.
                  electric-indent-inhibit t
                  lsp-semantic-tokens-enable t))
    (add-to-list 'auto-mode-alist '("\\.bend\\'" . bend-mode))
    (add-hook 'bend-mode-hook #'lsp-deferred)

    ;; Roc: roc-ts-mode and Eglot, as roc-lang.org/editors says. The
    ;; grammar comes from Nix (rocGrammar). Emacs 31 runs Eglot's Flymake
    ;; backend only in `trusted-content' unless it is marked safe.
    (put 'eglot-flymake-backend 'flymake-always-safe t)
    (with-eval-after-load 'eglot
      (add-to-list 'eglot-server-programs
                   '(roc-ts-mode . ("roc" "experimental-lsp"))))
    (add-hook 'roc-ts-mode-hook #'eglot-ensure)
    ;; The SPC c keys name lsp-mode commands; in an Eglot buffer, remap
    ;; them to Eglot's. (A buffer-local leader map loses to 'override.)
    (with-eval-after-load 'eglot
      (dolist (pair '((lsp-execute-code-action . eglot-code-actions)
                      (lsp-describe-thing-at-point . eldoc-doc-buffer)
                      (lsp-find-implementation . eglot-find-implementation)
                      (lsp-workspace-restart . eglot-reconnect)
                      (lsp-organize-imports . eglot-code-action-organize-imports)
                      (lsp-rename . eglot-rename)
                      (lsp-find-references . xref-find-references)
                      (lsp-find-type-definition . eglot-find-typeDefinition)))
        (define-key eglot-mode-map (vector 'remap (car pair)) (cdr pair))))
    (defun my/eglot-buffer-setup ()
      "K shows the server's documentation for the thing at point."
      (setq-local evil-lookup-func #'eldoc-doc-buffer))
    (add-hook 'eglot-managed-mode-hook #'my/eglot-buffer-setup)

    (defun my/bend-format-buffer ()
      "Format the buffer with `bolt format'.
    It formats a sibling temp file, so the nearest bolt.bend still applies."
      (interactive)
      (let ((tmp (make-temp-file (expand-file-name ".bolt-format-" default-directory)
                                 nil ".bend"))
            (formatted (generate-new-buffer " *bolt-format*")))
        (unwind-protect
            (progn
              (write-region nil nil tmp nil 'silent)
              (unless (zerop (call-process "bolt" nil formatted nil "format" tmp))
                (error "bolt format: %s"
                       (with-current-buffer formatted (string-trim (buffer-string)))))
              (with-current-buffer formatted
                (erase-buffer)
                (insert-file-contents tmp))
              (replace-buffer-contents formatted))
          (kill-buffer formatted)
          (delete-file tmp))))

    ;; Debugging through DAP. `SPC d d' offers the configurations for the
    ;; buffer's mode; each can be edited at the prompt before it starts.
    (defun my/python-interpreter ()
      "The project's Python: its .venv or venv, else python3 on exec-path."
      (or (seq-some (lambda (dir)
                      (when-let* ((root (locate-dominating-file
                                         default-directory
                                         (concat dir "/bin/python"))))
                        (expand-file-name (concat dir "/bin/python") root)))
                    '(".venv" "venv"))
          (executable-find "python3")
          (executable-find "python")))

    (defun my/rust-debug-program ()
      "target/debug/<package name> for the project's Cargo.toml."
      (let* ((root (dape-command-cwd))
             (toml (expand-file-name "Cargo.toml" root))
             (name (or (and (file-exists-p toml)
                            (with-temp-buffer
                              (insert-file-contents toml)
                              (and (re-search-forward "^\\[package\\]" nil t)
                                   (re-search-forward "^name *= *\"\\([^\"]+\\)\"" nil t)
                                   (match-string 1))))
                       (file-name-nondirectory (directory-file-name root)))))
        (file-name-concat "target" "debug" name)))

    (defun my/rust-lldb-init-commands ()
      "Load rustc's LLDB pretty-printers, as rust-lldb does."
      (if-let* ((sysroot (car (ignore-errors (process-lines "rustc" "--print" "sysroot")))))
          (vector (format "command script import %S"
                          (expand-file-name "lib/rustlib/etc/lldb_lookup.py" sysroot)))
        []))

    (with-eval-after-load 'dape
      (setq dape-buffer-window-arrangement 'right)
      (add-to-list 'dape-configs
                   '(rust-lldb
                     modes (rust-ts-mode rust-mode)
                     command "${pkgs.lldb}/bin/lldb-dap"
                     command-cwd dape-command-cwd
                     compile "cargo build"
                     :type "lldb-dap"
                     :request "launch"
                     :cwd "."
                     :program my/rust-debug-program
                     :initCommands my/rust-lldb-init-commands))
      (add-to-list 'dape-configs
                   '(c-lldb
                     modes (c-mode c-ts-mode)
                     command "${pkgs.lldb}/bin/lldb-dap"
                     command-cwd dape-command-cwd
                     :type "lldb-dap"
                     :request "launch"
                     :cwd "."
                     :program "a.out"))
      (add-to-list 'dape-configs
                   '(debugpy-project
                     modes (python-mode python-ts-mode)
                     command "${debugpyPython}/bin/python"
                     command-args ("-m" "debugpy.adapter" "--host" "127.0.0.1" "--port" :autoport)
                     port :autoport
                     :request "launch"
                     :type "python"
                     :cwd dape-cwd
                     :program dape-buffer-default
                     :python my/python-interpreter
                     :args []
                     :justMyCode nil
                     :console "integratedTerminal"
                     :showReturnValue t
                     :stopOnEntry nil)))

    ;; direnv per buffer, so servers, compilers and debuggers see a project's
    ;; .envrc (nix develop, devenv, venvs). Enabled last, as envrc asks, so
    ;; its hook runs before other modes start processes.
    (envrc-global-mode)

    ;; The database is in ~/notes, so Syncthing syncs it between machines.
    ;; Elfeed reads the index only when the database is not loaded, and the
    ;; daemon keeps it loaded. So q in the list saves and unloads it, and the
    ;; next M-x elfeed reads the copy that Syncthing brought. Keep elfeed open
    ;; on one machine at a time: the last save wins.
    (setq elfeed-db-directory "~/notes/.elfeed")
    (with-eval-after-load 'elfeed-search
      (keymap-set elfeed-search-mode-map "q" #'elfeed-db-unload))

    (setq elfeed-feeds
      '("https://nullprogram.com/feed"
        "https://planet.emacslife.com/atom.xml"
        "https://xkcd.com/atom.xml"
        "https://jack-clark.net/feed/"
        "https://simonwillison.net/atom/everything/"
        "https://www.nasa.gov/rss/dyn/lg_image_of_the_day.rss"
        "https://api.quantamagazine.org/feed/"
        "https://www.microsoft.com/en-us/research/feed/"
        "https://www.youtube.com/feeds/videos.xml?channel_id=UCoxcjq-8xIDTYp3uz647V5A"
        "https://www.jeremykun.com/feed/"
        "http://www.math.columbia.edu/~woit/wordpress/?feed=rss2"
        "http://blog.cleancoder.com/atom.xml"
        "http://www.aaronsw.com/2002/feeds/pgessays.rss"
        "https://medium.com/feed/netflix-techblog"
        "https://www.joelonsoftware.com/feed/"
        "https://latent.space/feed"
        "https://raw.githubusercontent.com/alan-turing-institute/ai-rss-feeds/refs/heads/main/feeds/tldr-ai.xml"
        "https://raw.githubusercontent.com/alan-turing-institute/ai-rss-feeds/refs/heads/main/feeds/the-batch.xml"
        "https://raw.githubusercontent.com/alan-turing-institute/ai-rss-feeds/refs/heads/main/feeds/anthropic-research.xml"
        "https://raw.githubusercontent.com/alan-turing-institute/ai-rss-feeds/refs/heads/main/feeds/anthropic-news.xml"
        "https://raw.githubusercontent.com/alan-turing-institute/ai-rss-feeds/refs/heads/main/feeds/claude-news.xml"
        "https://raw.githubusercontent.com/alan-turing-institute/ai-rss-feeds/refs/heads/main/feeds/cohere-blog.xml"
        "https://raw.githubusercontent.com/alan-turing-institute/ai-rss-feeds/refs/heads/main/feeds/mila-news.xml"
        "https://raw.githubusercontent.com/alan-turing-institute/ai-rss-feeds/refs/heads/main/feeds/mistral-news.xml"
        "https://raw.githubusercontent.com/alan-turing-institute/ai-rss-feeds/refs/heads/main/feeds/ai-rss-feeds-news.xml"
        "https://openai.com/news/rss.xml"
        "https://tldr.tech/api/rss/ai"
        "https://www.youtube.com/feeds/videos.xml?channel_id=UC2WmuBuFq6gL08QYG-JjXKw"
        "https://www.youtube.com/feeds/videos.xml?channel_id=UCOaO_RMYpcFH5uKt5M8FnDg"
        "https://www.youtube.com/feeds/videos.xml?channel_id=UCg8URTuNrV3yYHy9gZsK-zA"
        "https://www.youtube.com/feeds/videos.xml?channel_id=UCrSIvbFncPSlK6AdwE2QboA"
        "https://www.youtube.com/feeds/videos.xml?channel_id=UC0uTPqBCFIpZxlz_Lv1tk_g"
        "https://www.youtube.com/feeds/videos.xml?channel_id=UClWkDGXEzsh77GAhs90wpXw"
        "https://www.youtube.com/feeds/videos.xml?channel_id=UC2WHjPDvbE6O328n17ZGcfg"
        "https://www.youtube.com/feeds/videos.xml?channel_id=UCts-XMcexTiPSR8QbyRGFxA"
        "https://www.youtube.com/feeds/videos.xml?channel_id=UCYwLV1gDwzGbg7jXQ52bVnQ"))

    (setq empv-base-directory "~/Music")
    ;; The current track, for the mode line or for Waybar.
    (defun my/empv-mode-line ()
      (when (and (bound-and-true-p empv-media-title)
                 (memq (bound-and-true-p empv-player-state) '(playing caching paused)))
        (format " %s %s " (if (eq empv-player-state 'paused) "||" "♪") empv-media-title)))
    ${if waybarMusic then ''
    ;; Signal 8 makes Waybar run its custom/music module again.
    (defun my/empv-update-bar (_)
      (call-process "${pkgs.procps}/bin/pkill" nil 0 nil "-RTMIN+8" "waybar"))
    (add-hook 'empv-media-title-changed-hook #'my/empv-update-bar)
    (add-hook 'empv-player-state-changed-hook #'my/empv-update-bar)
    '' else ''
    (add-to-list 'global-mode-string '(:eval (my/empv-mode-line)) t)
    (add-hook 'empv-media-title-changed-hook (lambda (_) (force-mode-line-update t)))
    (add-hook 'empv-player-state-changed-hook (lambda (_) (force-mode-line-update t)))
    ''}  '';
  };

  # Read before the package system and default.el. Garbage collection ran
  # about 50 times during startup and took half of its 1.3 s; it is off
  # until gcmh-mode starts in emacs-startup-hook (see the IDE section).
  # The frame parameters keep the first frame from being drawn with bars
  # that default.el then removes.
  home.file.".emacs.d/early-init.el".text = ''
    ;;; early-init.el --- from home/users/hyperprior/emacs.nix  -*- lexical-binding: t -*-
    (setq gc-cons-threshold most-positive-fixnum
          gc-cons-percentage 0.6)
    (push '(menu-bar-lines . 0) default-frame-alist)
    (push '(tool-bar-lines . 0) default-frame-alist)
    (push '(vertical-scroll-bars) default-frame-alist)
    (setq frame-inhibit-implied-resize t)
  '';

  # nerd-icons draws with this font in graphical frames; terminal frames use
  # the terminal's own.
  home.packages = lib.optionals gui [ pkgs.nerd-fonts.symbols-only ];

  # The daemon runs as a systemd user service on Linux (started through a login
  # shell, so it sees the Nix profile's PATH) and as a launchd agent on macOS.
  services.emacs.enable = true;

  # Emacs decides a terminal frame's color depth from COLORTERM in the
  # *server's* environment, not the client's, so without this every
  # `emacsclient -nw` frame gets 256 colors and themes come out quantized.
  # Every terminal in use here (WezTerm, Ghostty, tmux with Tc) does 24-bit.
  # Guarded: on its own it would generate a unit with no ExecStart when a host
  # turns the daemon off.
  systemd.user.services.emacs = lib.mkIf config.services.emacs.enable {
    Service.Environment = [ "COLORTERM=truecolor" ];
  };
  launchd.agents.emacs.config.EnvironmentVariables.COLORTERM = "truecolor";

  # A terminal frame is set up by the *server's* ncurses, so the terminal
  # type has to be in the daemon's terminfo search path; the client's does
  # not count. launchd gives the agent a bare environment, and Nix's ncurses
  # leaves out xterm-kitty (the TERM Tern sets), so `emacsclient -nw` failed
  # with "Terminal type xterm-kitty is not defined". The systemd unit starts
  # through a login shell and already gets this from hm-session-vars.
  launchd.agents.emacs.config.EnvironmentVariables.TERMINFO_DIRS = builtins.concatStringsSep ":" [
    "${pkgs.kitty.terminfo}/share/terminfo"
    "${config.home.profileDirectory}/share/terminfo"
    "/usr/share/terminfo"
  ];

  # `-c -nw` opens a new terminal frame in the current terminal, like
  # `emacs -nw` would.
  # Aliases only reach interactive shells, so `emacs --batch` in scripts keeps
  # running the real binary.
  home.shellAliases.emacs = "emacsclient -c -nw";
}
