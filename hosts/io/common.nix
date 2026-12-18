# Shared NixOS config of the io hosts: CPU-only boxes with 16 GB of RAM that
# serve local models. colmena deploys them; see `colmenaHive` in flake.nix.
#
# Two ways to use the cluster together:
#
# - Ollama on every host, behind nginx on the head (`http://io1/`). nginx
#   sends each request to the least busy host. A model must fit in the RAM
#   of one host, so every host pulls the same models (loadModels below).
# - llama.cpp RPC: every host runs `ggml-rpc-server`, and the head runs
#   `llama-server` with the layers of one model split over all hosts
#   (`io.sharedModel`, served at `http://io1/shared/`). This is how a model
#   bigger than 16 GB fits, at the cost of network latency per token.
#
# Both share the same RAM, so do not load big models in both at once.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.io;
  host = config.networking.hostName;
  tailnet = "tail27c5.ts.net";
  ollamaPort = 11434;
  rpcPort = 50052;
  llamaServerPort = 8080;
  # nixpkgs builds llama.cpp without the RPC backend by default.
  llamaCppRpc = pkgs.llama-cpp.override { rpcSupport = true; };
  fqdn = peer: "${peer}.${tailnet}";
  builders = import ./builders.nix;
  cacheKeyFile = "/var/lib/secrets/harmonia.secret";
in
{
  imports = [ ../common/performance.nix ];

  options.io = {
    peers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      description = "Host names of all io hosts, this one included.";
    };
    head = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether this host runs nginx, the entry point of the cluster.";
    };
    sharedModel = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/var/lib/models/Qwen3-30B-A3B-Q4_K_M.gguf";
      description = ''
        GGUF file on the head that llama-server splits over the RPC workers
        of the other peers. The file must be readable by every user, because
        the service runs as a dynamic user. Only read on the head.
      '';
    };
  };

  config = lib.mkMerge [
    {
      assertions = [
        {
          assertion = config.fileSystems ? "/";
          message = ''
            hosts/${host}/hardware-configuration.nix is missing. On ${host}, run
            `nixos-generate-config --show-hardware-config`, save the output
            there and `git add` it: flakes ignore untracked files.
          '';
        }
      ];

      deployment.tags = [ "io" ] ++ lib.optional cfg.head "head";

      # Same as thunk. Check that /etc/nixos/configuration.nix on the host
      # also uses systemd-boot before the first deploy; override per host if not.
      boot.loader.systemd-boot.enable = lib.mkDefault true;
      boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;

      # As installed. io1 is on WiFi through NetworkManager, which keeps the
      # saved network in /etc/NetworkManager/system-connections. A deploy
      # without it would take the host off the network.
      networking.networkmanager.enable = true;
      # As installed; the WiFi driver can depend on a recent kernel.
      boot.kernelPackages = pkgs.linuxPackages_latest;

      time.timeZone = "America/New_York";
      i18n.defaultLocale = "en_US.UTF-8";

      nix = {
        settings = {
          experimental-features = [
            "nix-command"
            "flakes"
          ];
          # colmena copies closures as hyperprior.
          trusted-users = [ "@wheel" ];
        };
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
        # zsh, not nushell: colmena runs commands as `ssh host "a && b"`.
        shell = pkgs.zsh;
        openssh.authorizedKeys.keys = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGk8NduTCZhdl4eFIQ2bYj/RkYve8VPctYgviTgQ7G/Q"
        ];
      };
      programs.zsh.enable = true;

      # colmena activates without a TTY. The SSH key is the only way in.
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
        openFirewall = true;
      };

      # The model ports are open on the tailnet only. ggml-rpc-server has no
      # authentication and runs any tensor work that it receives.
      networking.firewall = {
        enable = true;
        interfaces.tailscale0.allowedTCPPorts = [
          ollamaPort
          rpcPort
        ]
        ++ lib.optional cfg.head 80
        ++ lib.optional cfg.head builders.cache.port;
      };

      environment.systemPackages = with pkgs; [
        git
        vim
        curl
        htop
        llamaCppRpc
      ];

      services.ollama = {
        enable = true;
        package = pkgs.ollama-cpu;
        host = "0.0.0.0";
        port = ollamaPort;
        # Every host needs the same models, because nginx can send a request
        # to any of them. A model must fit in about 12 GB.
        loadModels = [ ];
        environmentVariables = {
          # 16 GB holds one mid-size model and one request at a time.
          OLLAMA_MAX_LOADED_MODELS = "1";
          OLLAMA_NUM_PARALLEL = "1";
        };
      };

      systemd.services.llama-rpc = {
        description = "llama.cpp RPC worker";
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];
        # --cache keeps tensors that the head sent before, so a restart of
        # llama-server does not send the whole model over the network again.
        environment.LLAMA_CACHE = "/var/cache/llama-rpc";
        serviceConfig = {
          ExecStart = lib.concatStringsSep " " [
            "${llamaCppRpc}/bin/ggml-rpc-server"
            "--host 0.0.0.0"
            "--port ${toString rpcPort}"
            "--cache"
          ];
          DynamicUser = true;
          CacheDirectory = "llama-rpc";
          Restart = "on-failure";
        };
      };

      home-manager.useGlobalPkgs = true;
      home-manager.useUserPackages = true;
    }

    {
      # Remote builds from the other NixOS machines (hosts/common/io-client.nix)
      # log in as nix-ssh, which can only talk to the Nix daemon. It must be
      # trusted to build the derivations it is sent, so only the root keys
      # in builders.nix get in.
      nix.sshServe = {
        enable = true;
        protocol = "ssh-ng";
        write = true;
        trusted = true;
        keys = builders.clientKeys;
      };

      # The peers fetch what the head already built, once its cache has a key.
      nix.settings = lib.mkIf (builders.cache.publicKey != null && host != builders.cache.host) {
        extra-substituters = [ "http://${fqdn builders.cache.host}:${toString builders.cache.port}" ];
        extra-trusted-public-keys = [ builders.cache.publicKey ];
      };
    }

    (lib.mkIf cfg.head {
      # Binary cache of the head's store, signed with the key in builders.nix.
      # Socket and service stay off until the key file exists.
      services.harmonia.cache = {
        enable = true;
        signKeyPaths = [ cacheKeyFile ];
        settings.bind = "[::]:${toString builders.cache.port}";
      };
      systemd.sockets.harmonia.unitConfig.ConditionPathExists = cacheKeyFile;
      systemd.services.harmonia.unitConfig.ConditionPathExists = cacheKeyFile;

      services.nginx = {
        enable = true;
        recommendedProxySettings = true;
        # Generation of a long answer can take minutes on a CPU.
        proxyTimeout = "600s";
        # MagicDNS. With `resolve` below, nginx starts even when a peer is
        # offline or not in the tailnet yet, and picks it up later.
        resolver = {
          addresses = [ "100.100.100.100" ];
          valid = "30s";
          ipv6 = false;
        };
        upstreams.ollama = {
          servers = lib.genAttrs (map (peer: "${fqdn peer}:${toString ollamaPort}") cfg.peers) (_: {
            resolve = true;
          });
          extraConfig = ''
            zone ollama 64k;
            least_conn;
          '';
        };
        virtualHosts.cluster = {
          default = true;
          extraConfig = ''
            # Stream tokens as they come.
            proxy_buffering off;
            client_max_body_size 64m;
          '';
          # Ollama API and its OpenAI-compatible /v1.
          locations."/".proxyPass = "http://ollama";
          locations."/shared/" = lib.mkIf (cfg.sharedModel != null) {
            proxyPass = "http://127.0.0.1:${toString llamaServerPort}/";
          };
        };
      };

      services.llama-cpp = lib.mkIf (cfg.sharedModel != null) {
        enable = true;
        package = llamaCppRpc;
        settings = {
          host = "127.0.0.1";
          port = llamaServerPort;
          model = cfg.sharedModel;
          # The head's own CPU takes a share of the layers too.
          rpc = lib.concatMapStringsSep "," (peer: "${fqdn peer}:${toString rpcPort}") (
            lib.remove host cfg.peers
          );
        };
      };
    })
  ];
}
