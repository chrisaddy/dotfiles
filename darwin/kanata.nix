# Home-row mods on macOS, the same as keyd on thunk: hold a/s/d/f or
# j/k/l/; for a modifier, tap for the letter. keyd is Linux only; kanata does
# the same work here through the Karabiner DriverKit virtual keyboard.
#
# After the first switch, give these permissions once:
#
#   1. System Settings > General > Login Items & Extensions > Driver
#      Extensions: turn on .Karabiner-VirtualHIDDevice-Manager.
#   2. System Settings > Privacy & Security > Input Monitoring and
#      Accessibility: add the kanata binary to both
#      (`readlink -f /run/current-system/sw/bin/kanata`).
#
# The permissions of step 2 are for one store path. When kanata changes
# version, remove the old entries and add the new binary again.
# Logs: /var/log/kanata.log.
{ lib, pkgs, ... }:

let
  kanata = pkgs.kanata;
  # kanata speaks the protocol of one driver version only.
  driver = pkgs.karabiner-dk.override {
    driver-version = kanata.passthru.darwinDriverVersion;
  };
  pqrs = "${driver}/Library/Application Support/org.pqrs/Karabiner-DriverKit-VirtualHIDDevice";
  # macOS activates a system extension only from an app in /Applications,
  # and not through a symlink.
  managerApp = "/Applications/.Karabiner-VirtualHIDDevice-Manager.app";

  # The same keys and modifiers as services.keyd in hosts/thunk. Meta is
  # Command on the Mac. Like keyd's overloadt, a key is a modifier only when
  # it is held for the full 200 ms, so fast overlapping taps type both letters.
  homeRow = {
    a = "lsft";
    s = "lmet";
    d = "lctl";
    f = "lalt";
    j = "ralt";
    k = "rctl";
    l = "rmet";
    ";" = "rsft";
  };
  # Caps Lock and Escape change places.
  layer = {
    caps = "esc";
    esc = "caps";
  }
  // lib.mapAttrs (key: modifier: "(tap-hold 200 200 ${key} ${modifier})") homeRow;
  keys = lib.attrNames layer;
  config = pkgs.writeText "kanata.kbd" ''
    (defcfg
      process-unmapped-keys yes)
    (defsrc ${lib.concatStringsSep " " keys})
    (deflayer base
      ${lib.concatMapStringsSep "\n  " (key: layer.${key}) keys})
  '';
in
{
  environment.systemPackages = [ kanata ];

  system.activationScripts.preActivation.text = ''
    rm -rf ${managerApp}
    cp -R ${driver}${managerApp} ${managerApp}
  '';

  launchd.daemons = {
    # Asks macOS to load the driver. It waits until you approve it (step 1),
    # so it runs here and not in the activation script.
    karabiner-vhid-activate = {
      command = "${managerApp}/Contents/MacOS/Karabiner-VirtualHIDDevice-Manager activate";
      serviceConfig.RunAtLoad = true;
    };

    karabiner-vhid-daemon = {
      command = "\"${pqrs}/Applications/Karabiner-VirtualHIDDevice-Daemon.app/Contents/MacOS/Karabiner-VirtualHIDDevice-Daemon\"";
      serviceConfig = {
        ProcessType = "Interactive";
        RunAtLoad = true;
        KeepAlive = true;
      };
    };

    kanata = {
      serviceConfig = {
        ProgramArguments = [
          "${kanata}/bin/kanata"
          "--cfg"
          "${config}"
        ];
        ProcessType = "Interactive";
        RunAtLoad = true;
        # It fails until the driver runs and it has Input Monitoring.
        KeepAlive = true;
        ThrottleInterval = 10;
        StandardOutPath = "/var/log/kanata.log";
        StandardErrorPath = "/var/log/kanata.log";
      };
    };
  };
}
