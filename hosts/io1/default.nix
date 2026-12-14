{ lib, ... }:

{
  # Generated on the host; see the assertion in ../io/common.nix.
  imports = lib.optional (builtins.pathExists ./hardware-configuration.nix) ./hardware-configuration.nix;

  # nginx entry point of the cluster: http://io1/ (Ollama), http://io1/shared/.
  io.head = true;

  # Must match `system.stateVersion` in /etc/nixos/configuration.nix on io1.
  # Never bump it on upgrade.
  system.stateVersion = "26.05";
}
