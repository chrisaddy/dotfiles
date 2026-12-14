{ lib, ... }:

{
  # Generated on the host; see the assertion in ../io/common.nix.
  imports = lib.optional (builtins.pathExists ./hardware-configuration.nix) ./hardware-configuration.nix;

  # Must match `system.stateVersion` in /etc/nixos/configuration.nix on io3.
  # Never bump it on upgrade.
  system.stateVersion = "26.05";
}
