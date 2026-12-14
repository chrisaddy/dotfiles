{
  pkgs,
  lib,
  username,
  headless ? false,
  # Whether a desktop belongs on this machine. Defaults to the headless
  # answer, but is independent: WSL wants the full toolchain and no
  # compositor. See mkHome in flake.nix.
  gui ? !headless,
  ...
}:
let
  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
  isLinux = pkgs.stdenv.hostPlatform.isLinux;
in
{
  imports = [
    ./programs/atuin.nix
    ./programs/bash.nix
    ./programs/bat.nix
    ./programs/bend.nix
    ./programs/btm.nix
    ./programs/emacs.nix
    ./programs/lazygit.nix
    ./programs/mise.nix
    ./programs/neovim.nix
    # ./programs/notes.nix
    ./programs/scripts.nix
    ./programs/starship.nix
    ./programs/tmux.nix
    ./programs/zoxide.nix
    ./programs/zsh.nix
  ]
  ++ lib.optionals (!headless) [
    # Nushell is the login shell everywhere except the headless VMs, which
    # keep zsh: bootstrap.sh and exevm drive them with `ssh host "a && b"`,
    # which nushell cannot parse.
    ./programs/nushell.nix
    ./programs/common-lisp.nix
    ./programs/rex.nix
  ]
  ++ lib.optionals gui [
    ./programs/aerospace.nix
    ./programs/niri.nix
    ./programs/sketchybar.nix
    ./programs/waybar.nix
  ];

  home = {
    username = username;
    homeDirectory = if isDarwin then "/Users/${username}" else "/home/${username}";
    stateVersion = "24.11";

    packages =
      with pkgs;
      [
        blender
        # SSL certs (needed for nix-installed tools on macOS)
        cacert
        codegraph
        duckdb

        sioyek

        # Core tools
        bandwhich
        cloc
        curl
        dust
        fd
        worktrunk
        worktrunk-sync
        jq
        lsof
        ripgrep
        tree
        wget

        nyxt
        claude-code
        omp

        # Development
        git
        hunk
        lazygit
        gh
        nodejs
        pnpm
        sqlite
        newman
        pre-commit

        cf

        # python
        ruff
        basedpyright
        pyright

        # Shell tools
        starship
        zoxide
        carapace
        bat
        sesh # session picker behind tmux prefix+o
        direnv
        # Claude Code's PreToolUse hook calls `rtk`. The hook's non-interactive
        # zsh only gets home.sessionPath, so rtk must live in the profile.
        rtk

        # Networking
        tailscale

        # C
        clang

        # Rust
        cargo
        rustc
        cargo-clean-recursive

        # Nix
        nh
        devenv
        # devenv 2.2.1+ vendors its own bin/secretspec, which collides with the
        # standalone package in buildEnv. hiPrio keeps this explicit 0.17.0 as
        # the one on PATH.
        (lib.hiPrio secretspec)

      ]
      ++ lib.optionals isDarwin [
        libiconv
        coreutils # GNU coreutils; BSD versions lack flags some tooling expects
      ]
      ++ lib.optionals isLinux [
        # Both wrappers ship bin/cc, c++ and cpp, and nixpkgs already marks gcc
        # lowPrio, so it ties with clang in buildEnv. hiPrio keeps those names
        # on gcc; `clang` itself is unaffected.
        (lib.hiPrio gcc)
      ]
      ++ lib.optionals (!headless) [
        # Full dev environment extras
        fzf
        ninja
        shfmt # :lang sh — format
        shellcheck # :lang sh — lint
        nixfmt # :lang nix — format (nixfmt-rfc-style is now an alias for this)
        rust-analyzer
        rustfmt # :lang rust — format-on-save
        clippy # rust-analyzer's check on save (cargo clippy)
        lldb
        clang-tools # clangd, clang-format, clang-tidy
        # Haskell. haskell-language-server is built for this ghc; the wrapper
        # picks it when a project uses the same version.
        ghc
        cabal-install
        haskell-language-server
        # marksman
        markdown-oxide
        yaml-language-server # :lang yaml
        tree-sitter # grammar CLI for neovim/helix

        tuxedo

        gmp
        m4
        pkg-config
        unzip

        # azure-cli
        ffmpeg
        graphviz
      ];
  };

  # Spotlight and Launchpad skip symlinks, so linkApps (the default before
  # stateVersion 25.11) left Nix apps unlaunchable from them. A stray app with
  # the same name, such as a downloaded Emacs.app, opened instead. copyApps
  # puts real bundles in ~/Applications/Home Manager Apps.
  targets.darwin = lib.mkIf isDarwin {
    copyApps.enable = true;
    linkApps.enable = false;
  };

  # Lets fontconfig on Linux find fonts in the Home Manager profile.
  fonts.fontconfig.enable = gui;

  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
    NIX_SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
    SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
    NPM_CONFIG_PREFIX = "$HOME/.npm-global";
  }
  // lib.optionalAttrs isDarwin {
    LIBRARY_PATH = lib.makeLibraryPath [
      pkgs.libiconv
    ];
  };

  # One definition for every shell: Home Manager merges home.shellAliases into
  # bash, zsh and nushell alike. They used to be declared per-shell, which
  # drifted — zsh aliased `ls` to `exa`, a package that is not installed, while
  # nushell correctly used `eza`.
  home.shellAliases = {
    ccc = "claude --dangerously-skip-permissions";
  };

  home.sessionPath = [ "$HOME/.npm-global/bin" ];

  programs.git = {
    enable = true;
    signing.format = null;
    settings = {
      user = {
        name = "chrisaddy";
        email = "chris.william.addy@gmail.com";
      };
      credential."https://github.com".helper = "!gh auth git-credential";
    };
  };

  programs.home-manager.enable = true;

  xdg.enable = true;
}
