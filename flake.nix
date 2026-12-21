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
    # Autolith pins the nixpkgs/Quicklisp set used by its Lisp images.
    autolith.url = "github:lambda-symbolics/autolith";
    # Deploys the io hosts (`colmena apply`); see hosts/io/common.nix.
    colmena = {
      url = "github:zhaofengli/colmena";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Terminal-first Wayland compositor, a greetd session on thunk; built by
    # pkgs/ratspace from this source (no flake upstream).
    ratspace = {
      url = "github:orhun/ratspace";
      flake = false;
    };
    # Willa's own dotfiles (private): her Home Manager module, loaded by the
    # willa role on unicorn. git+ssh so the fetch uses your GitHub SSH key.
    # Her changes arrive with `nix flake update willa-dotfiles`.
    willa-dotfiles = {
      url = "git+ssh://git@github.com/chrisaddy/willa-dotfiles";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nixvim.follows = "nixvim";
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
      autolith,
      colmena,
      ratspace,
      willa-dotfiles,
      ...
    }:
    let
      forAllSystems = nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
        "x86_64-darwin"
      ];
      # `roles` picks the Home Manager role modules in home/roles; see
      # home/default.nix. Every machine gets base.
      allRoles = [
        "dev"
        "workstation"
        "desktop"
        "hyperprior"
      ];
      mkHome =
        system: username:
        {
          roles ? allRoles,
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
              roles
              windowsProfile
              nixvim
              bolt
              autolith
              ;
          };
        };
      # ./home for one user of a NixOS host with several users. Home Manager's
      # extraSpecialArgs are shared by every user of the host, so this passes
      # this user's own `roles` to home/default.nix (the only module that
      # reads it). setFunctionArgs keeps the argument names the module system
      # looks at to pass pkgs, lib and the rest.
      homeWithRoles =
        roles:
        let
          home = import ./home;
        in
        nixpkgs.lib.setFunctionArgs (args: home (args // { inherit roles; })) (builtins.functionArgs home);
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
      # Packages that are not in nixpkgs, as pkgs.<name>.
      overlays.default = final: _: {
        ratspace = final.callPackage ./pkgs/ratspace { src = ratspace; };
      };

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
                # Servers: base only, no editors or GUI apps.
                roles = [ ];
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
              roles = allRoles;
              windowsProfile = null;
              inherit nixvim bolt autolith;
            };
          }
        ];
      };

      # Intel UHD 620 laptop with ratspace and Hyprland (hosts/common/desktops.nix). Full dev
      # toolchain and nushell via Home Manager; the login shell stays zsh (see
      # hosts/thunk/configuration.nix).
      nixosConfigurations.thunk = nixpkgs.lib.nixosSystem {
        modules = [
          ./hosts/thunk/configuration.nix
          { nixpkgs.overlays = [ self.overlays.default ]; }
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.hyperprior = import ./home;
            home-manager.extraSpecialArgs = {
              username = "hyperprior";
              roles = allRoles;
              windowsProfile = null;
              inherit nixvim bolt autolith;
            };
          }
        ];
      };

      # Willa's ThinkPad: ratspace/Hyprland like thunk, with parental
      # controls (hosts/unicorn/parental-controls.nix). willa gets dev and
      # desktop and her own willa role (starter editor configs), without the
      # hyperprior role: no AI tools.
      # hyperprior, for maintenance over SSH, gets dev and hyperprior.
      nixosConfigurations.unicorn = nixpkgs.lib.nixosSystem {
        modules = [
          ./hosts/unicorn/configuration.nix
          { nixpkgs.overlays = [ self.overlays.default ]; }
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.willa = homeWithRoles [
              "dev"
              "desktop"
              "willa"
            ];
            home-manager.users.hyperprior = homeWithRoles [
              "dev"
              "hyperprior"
            ];
            home-manager.extraSpecialArgs = {
              # base.nix's fallback only: the NixOS module sets each user's
              # home.username and home.homeDirectory itself.
              username = "willa";
              roles = [ ];
              windowsProfile = null;
              inherit
                nixvim
                bolt
                autolith
                willa-dotfiles
                ;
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
          # emulator — WSLg is not where ratspace/waybar/foot earn their keep.
          wslHome = mkHome "x86_64-linux" "chris" {
            roles = [
              "dev"
              "workstation"
              "hyperprior"
            ];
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
          "exedev@linux" = mkHome "x86_64-linux" "exedev" {
            roles = [
              "dev"
              "hyperprior"
            ];
          };
          # WSL2 Arch
          "chris@linux" = wslHome;
          "chris" = wslHome;
        };
    };
}
