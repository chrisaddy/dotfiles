{
  description = "Home Manager and nix-darwin configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:LnL7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixvim = {
      url = "github:nix-community/nixvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Linter, formatter and language server for Bend 2; not in nixpkgs.
    bolt = {
      url = "github:Emerging-Patterns/bolt";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Emacs Wayland Manager: the compositor on thunk.
    ewm = {
      url = "git+https://codeberg.org/ezemtsov/ewm";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Deploys the io hosts (`colmena apply`); see hosts/io/common.nix.
    colmena = {
      url = "github:zhaofengli/colmena";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      nix-darwin,
      nixvim,
      bolt,
      ewm,
      colmena,
      ...
    }:
    let
      forAllSystems = nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
        "x86_64-darwin"
      ];
      # `headless` means a lightweight VM: no nushell login shell (bootstrap.sh
      # and exevm drive these with `ssh host "a && b"`, which nu cannot parse)
      # and none of the heavy dev toolchain. `gui` is the separate question of
      # whether a compositor/terminal/browser belong here; it defaults to the
      # headless answer but is set independently for WSL, which wants the full
      # toolchain with no desktop.
      mkHome =
        system: username:
        {
          headless ? false,
          gui ? !headless,
          # The Windows user profile as WSL sees it (`/mnt/c/Users/<name>`),
          # or null off WSL. Windows programs such as WezTerm read their
          # config from there, not from the WSL home.
          windowsProfile ? null,
        }:
        home-manager.lib.homeManagerConfiguration {
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfree = true;
          };
          modules = [
            ./home
          ];
          extraSpecialArgs = {
            inherit
              username
              headless
              gui
              windowsProfile
              nixvim
              bolt
              ;
          };
        };
      # CPU-only model servers, deployed with colmena over Tailscale. io1 is
      # the head (nginx). To grow the cluster, add a name here, a hosts/<name>/
      # directory and a nixosConfigurations line below; see hosts/io/common.nix.
      ioHosts = [
        "io1"
        "io2"
        "io3"
      ];
    in
    {
      # `nix run .#colmena -- apply` deploys all io hosts; `--on io2` picks one.
      packages = forAllSystems (system: {
        colmena = colmena.packages.${system}.colmena;
      });

      colmenaHive = colmena.lib.makeHive (
        {
          meta = {
            nixpkgs = import nixpkgs { system = "x86_64-linux"; };
          };
          defaults =
            { name, ... }:
            {
              imports = [
                ./hosts/io/common.nix
                (./hosts + "/${name}")
                home-manager.nixosModules.home-manager
              ];
              networking.hostName = name;
              io.peers = ioHosts;
              deployment = {
                targetHost = "${name}.tail27c5.ts.net";
                targetUser = "hyperprior";
                # The Mac cannot build x86_64-linux, so each host builds its
                # own system from the flake.
                buildOnTarget = true;
              };
              home-manager.users.hyperprior = import ./home;
              home-manager.extraSpecialArgs = {
                username = "hyperprior";
                headless = true;
                gui = false;
                windowsProfile = null;
                inherit nixvim bolt;
              };
            };
        }
        // nixpkgs.lib.genAttrs ioHosts (_: { })
      );

      darwinConfigurations."olympus-3" = nix-darwin.lib.darwinSystem {
        modules = [
          ./darwin
          home-manager.darwinModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.chrisaddy = import ./home;
            home-manager.extraSpecialArgs = {
              username = "chrisaddy";
              headless = false;
              gui = true;
              windowsProfile = null;
              inherit nixvim bolt;
            };
          }
        ];
      };

      # Intel UHD 620 box running EWM (Emacs as the Wayland compositor). Full dev
      # toolchain and nushell via Home Manager; the login shell stays zsh (see
      # hosts/thunk/configuration.nix).
      nixosConfigurations.thunk = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit ewm; };
        modules = [
          ./hosts/thunk/configuration.nix
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.hyperprior = import ./home;
            home-manager.extraSpecialArgs = {
              username = "hyperprior";
              headless = false;
              gui = true;
              windowsProfile = null;
              inherit nixvim bolt;
            };
          }
        ];
      };

      # The io hosts as plain NixOS systems, for a local switch on the host:
      # `sudo nixos-rebuild switch --flake ~/dotfiles#io1`.
      nixosConfigurations.io1 = self.colmenaHive.nodes.io1;
      nixosConfigurations.io2 = self.colmenaHive.nodes.io2;
      nixosConfigurations.io3 = self.colmenaHive.nodes.io3;

      homeConfigurations =
        let
          darwinHome = mkHome "aarch64-darwin" "chrisaddy" { };
          linuxHome = mkHome "x86_64-linux" "chrisaddy" { };
          # WSL2 Arch box: full dev toolchain, but no compositor or terminal
          # emulator — WSLg is not where niri/waybar/ghostty earn their keep.
          wslHome = mkHome "x86_64-linux" "chris" {
            gui = false;
            windowsProfile = "/mnt/c/Users/ChrisAddy";
          };
        in
        {
          # nh auto-detection (user@hostname)
          "chrisaddy@olympus-3" = darwinHome;
          "chrisaddy" = darwinHome;
          # Explicit platform targets
          "chrisaddy@darwin" = darwinHome;
          "chrisaddy@darwin-x86" = mkHome "x86_64-darwin" "chrisaddy" { };
          "chrisaddy@linux" = linuxHome;
          "chrisaddy@linux-arm" = mkHome "aarch64-linux" "chrisaddy" { };
          # exe.dev VM (lightweight, headless)
          "exedev@linux" = mkHome "x86_64-linux" "exedev" { headless = true; };
          # WSL2 Arch
          "chris@linux" = wslHome;
          "chris" = wslHome;
        };
    };
}
