# Sends Nix builds to the io hosts and fetches from their cache, so a
# laptop does not compile on battery. The hosts and keys are in
# hosts/io/builders.nix.
#
# Only the Nix daemon (root) uses this. It logs in with
# /root/.ssh/nix-builder, made once on each client:
#   sudo ssh-keygen -t ed25519 -N "" -C "nix-builder@$(hostname)" -f /root/.ssh/nix-builder
# and its .pub goes in clientKeys in builders.nix, followed by a deploy of
# the io hosts. Away from the tailnet, connections fail after
# connect-timeout and Nix builds locally.
{ lib, ... }:
let
  io = import ../io/builders.nix;
  fqdn = host: "${host}.${io.tailnet}";
  cacheUrl = "http://${fqdn io.cache.host}:${toString io.cache.port}";
in
{
  nix.distributedBuilds = true;
  nix.buildMachines = map (host: {
    hostName = fqdn host;
    sshUser = "nix-ssh";
    sshKey = "/root/.ssh/nix-builder";
    protocol = "ssh-ng";
    system = "x86_64-linux";
    inherit (io) maxJobs;
    # Preferred over the local machine, which keeps building when no
    # builder answers.
    speedFactor = 2;
    supportedFeatures = [ "big-parallel" ];
  }) (lib.attrNames io.hostKeys);

  nix.settings = {
    # The builders fetch from cache.nixos.org themselves instead of
    # receiving every dependency over the tailnet from here.
    builders-use-substitutes = true;
  }
  // lib.optionalAttrs (io.cache.publicKey != null) {
    extra-substituters = [ cacheUrl ];
    extra-trusted-public-keys = [ io.cache.publicKey ];
  };

  # root's SSH would otherwise stop at the unknown host key.
  programs.ssh.knownHosts = lib.mapAttrs' (host: key: {
    name = fqdn host;
    value.publicKey = key;
  }) io.hostKeys;
}
