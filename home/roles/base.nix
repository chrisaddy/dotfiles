# Every machine, servers included: the shell, the multiplexer, git and the
# small CLI tools. Keep this light; it is the whole profile on the io hosts.
{
  pkgs,
  lib,
  username,
  gui,
  ...
}:
let
  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
in
{
  imports = [
    ../programs/atuin.nix
    ../programs/bash.nix
    ../programs/bat.nix
    ../programs/btm.nix
    ../programs/lazygit.nix
    ../programs/scripts.nix
    ../programs/starship.nix
    ../programs/tmux.nix
    ../programs/zoxide.nix
    ../programs/zsh.nix
  ];

  home = {
    # Defaults: on NixOS, Home Manager sets both from users.users, so a host
    # with several users (unicorn) gets each user's own, not `username`.
    username = lib.mkDefault username;
    homeDirectory = lib.mkDefault (if isDarwin then "/Users/${username}" else "/home/${username}");
    stateVersion = "24.11";

    packages =
      with pkgs;
      [
        # SSL certs (needed for nix-installed tools on macOS)
        cacert

        # Core tools
        bandwhich
        cloc
        curl
        dust
        fd
        jq
        lsof
        ripgrep
        tree
        wget

        git
        lazygit
        # The git credential helper below calls it.
        gh

        # Shell tools
        starship
        zoxide
        # zsh.nix sources its completions.
        carapace
        bat
        sesh # session picker behind tmux prefix+o
        direnv

        # Networking
        tailscale

        # Nix
        nh
      ]
      ++ lib.optionals isDarwin [
        libiconv
        coreutils # GNU coreutils; BSD versions lack flags some tooling expects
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

  # Lets fontconfig on Linux find fonts in the Home Manager profile. Set in
  # both directions: on a NixOS host it is otherwise on by default.
  fonts.fontconfig.enable = gui;

  home.sessionVariables = {
    # The dev role sets nvim. Without it, the system vim is the editor.
    EDITOR = lib.mkDefault "vim";
    VISUAL = lib.mkDefault "vim";
    NIX_SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
    SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
  }
  // lib.optionalAttrs isDarwin {
    LIBRARY_PATH = lib.makeLibraryPath [
      pkgs.libiconv
    ];
  };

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
