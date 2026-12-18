# Speed settings shared by every NixOS host (thunk and the io hosts). The
# laptop-only power settings, and the boot changes that are only worth
# their risk on a machine with a keyboard attached, are in
# hosts/thunk/configuration.nix.
{ lib, ... }:
{
  # Compressed swap in RAM, used before the disk swap (it has a higher
  # priority). memoryPercent is a cap, not a reservation.
  zramSwap = {
    enable = true;
    algorithm = "zstd";
  };

  # Builds and garbage collection yield to everything else, so a rebuild no
  # longer makes the desktop (or Ollama, on the io hosts) stutter.
  nix.daemonCPUSchedPolicy = "idle";
  nix.daemonIOSchedClass = "idle";
  nix.settings = {
    # Seconds before an unreachable substituter or remote builder is
    # skipped. Nix's default waits for the OS TCP timeout.
    connect-timeout = 5;
  };

  services.journald.settings.Journal.SystemMaxUse = "200M";

  # The NixOS manual (HTML) is rebuilt with every options change, which
  # slows evaluation. `man configuration.nix` and the other man pages stay.
  documentation.nixos.enable = false;

  # Home Manager runs compinit for the user, with a cached dump
  # (home/programs/zsh.nix). The system /etc/zshrc ran it a second time,
  # with the slow security check: about 100 ms of every shell start.
  programs.zsh.enableGlobalCompInit = lib.mkDefault false;
}
