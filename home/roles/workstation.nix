# The full workstations (the Macs, thunk, WSL): the heavy toolchain, the
# language servers, nushell as the login shell and Syncthing for ~/notes.
# The exe.dev VMs skip it and stay on zsh, because bootstrap.sh and exevm
# drive them with `ssh host "a && b"`, which nushell cannot parse.
{ lib, pkgs, ... }:
{
  imports = [
    ../programs/nushell.nix
    ../programs/rex.nix
    ../programs/syncthing.nix
  ];

  home.packages =
    with pkgs;
    [
      devenv
      fzf
      ninja
      shfmt # :lang sh — format
      shellcheck # :lang sh — lint
      nixfmt # :lang nix — format (nixfmt-rfc-style is now an alias for this)
      rust-analyzer
      rustfmt # :lang rust — format-on-save
      clippy # rust-analyzer's check on save (cargo clippy)
      clang-tools # clangd, clang-format, clang-tidy
      # Haskell. haskell-language-server is built for this ghc; the wrapper
      # picks it when a project uses the same version.
      ghc
      cabal-install
      # On NixOS stack turns on its Nix integration by itself, because its
      # downloaded GHC binaries do not run there.
      stack
      haskell-language-server
      haskellPackages.hlint # lint CLI; HLS also shows hlint hints
      haskellPackages.fourmolu # formatter CLI
      haskellPackages.ghcid # fast reload loop: `ghcid -c "stack ghci"`
      roc # also its language server: `roc experimental-lsp`
      # marksman
      markdown-oxide
      yaml-language-server # :lang yaml
      tree-sitter # grammar CLI for neovim/helix

      tuxedo

      gmp
      m4
      pkg-config
      unzip

      # LaTeX: TeX Live from nixpkgs, the same on macOS and Linux. The medium
      # scheme holds the common packages; add one with `ps.<name>` below
      # instead of tlmgr, which cannot write to the Nix store.
      (texliveMedium.withPackages (
        ps: with ps; [
          latexmk
          biber
          biblatex
          chktex
          latexindent
        ]
      ))

      # azure-cli
      ffmpeg
      graphviz
      mpv
      yt-dlp
    ]
    # webcamize uses v4l2loopback, which exists only on Linux.
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.webcamize ];
}
