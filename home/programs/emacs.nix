{
  config,
  pkgs,
  ...
}:
let
  # Runs only debugpy's adapter. The program itself runs under the project's
  # interpreter (dape's `:python`), which therefore needs no debugpy of its
  # own; this interpreter is not put on PATH.
  debugpyPython = pkgs.python3.withPackages (ps: [ ps.debugpy ]);
in
{
  programs.emacs = {
    enable = true;
    package = pkgs.emacs;
    extraPackages = epkgs: [
      epkgs.corfu
      epkgs.dape
      epkgs.envrc
      epkgs.general
      epkgs.haskell-mode
      epkgs.lsp-haskell
      epkgs.lsp-mode
      epkgs.lsp-pyright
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
      ]))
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
      "bk"  '(kill-buffer :which-key "kill buffer")
      "f"   '(:ignore t :which-key "files")
      "ff"  '(find-file :which-key "find file")
      "o"   '(:ignore t :which-key "org")
      "oa"  '(org-agenda :which-key "org agenda")
      "oc"  '(org-capture :which-key "org capture")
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
      "SPC" '(execute-extended-command :which-key "M-x"))

    (define-key minibuffer-local-map (kbd "<escape>") #'abort-recursive-edit)

    ;;; IDE: Rust, Python, C, Haskell and Bend 2.
    ;; Servers come from PATH, so a project's direnv (envrc below) can
    ;; swap in its own toolchain: rust-analyzer, basedpyright and ruff,
    ;; clangd, haskell-language-server-wrapper, bolt.

    ;; LSP traffic is bulky JSON; the defaults make Emacs read it in small
    ;; chunks and collect garbage constantly.
    (setq read-process-output-max (* 1024 1024)
          gc-cons-threshold (* 64 1024 1024))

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
