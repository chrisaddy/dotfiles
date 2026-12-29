{
  description = "Home Manager and nix-darwin configuration";
  outputs =
    { self, ... }@args:
    let
      inputs = (import ./.tack) { overrides = args.tackOverrides or { }; };
      inherit (inputs)
        nixpkgs
        home-manager
        nix-darwin
        nixvim
        colmena
        ratspace
        ;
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
            overlays = [ self.overlays.default ];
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
      # Packages that are not in nixpkgs, as pkgs.<name>.
      overlays.default = nixpkgs.lib.composeExtensions (import ./pkgs/fixes.nix) (
        final: _: {
          ratspace = final.callPackage ./pkgs/ratspace { src = ratspace; };
        }
      );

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
                inherit nixvim;
              };
            };
        }
        // nixpkgs.lib.genAttrs ioHosts (_: { })
      );

      darwinConfigurations."olympus-3" = nix-darwin.lib.darwinSystem {
        modules = [
          ./darwin
          { nixpkgs.overlays = [ self.overlays.default ]; }
          home-manager.darwinModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.chrisaddy = import ./home;
            home-manager.extraSpecialArgs = {
              username = "chrisaddy";
              roles = allRoles;
              windowsProfile = null;
              inherit nixvim;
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
              inherit nixvim;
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
