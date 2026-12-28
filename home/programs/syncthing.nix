# Syncthing keeps ~/notes the same on the workstations and the phone, peer to
# peer. It replaced Obsidian Sync. Peers find each other by Syncthing's own
# discovery (the LAN broadcast and the global discovery servers) and fall
# back to the public relays when no direct connection works, e.g. from WSL
# behind its NAT. Relayed traffic is end-to-end encrypted.
#
# Each machine makes its own key on the first start of the service, or with
# `syncthing generate --home=<dir>`. The key stays on the machine and out of
# this repo; only the device ID below is public. To add a machine:
#
#   1. Switch on it once, so the service starts and makes the key.
#   2. Get the ID: `syncthing device-id --home=<dir>` (dir: below).
#   3. Put the ID in `devices`, then switch on every machine.
#
# <dir> is ~/Library/Application Support/Syncthing on macOS and
# ~/.local/state/syncthing on Linux. The web UI is http://127.0.0.1:8384.
#
# Home Manager overwrites the device and folder lists on every switch, so a
# device added in the web UI is gone after the next switch: add it here.
{ config, lib, ... }:
let
  # Keys are the device names shown in the web UI. `id = null` means that
  # the machine has no key yet; it is left out until it has one.
  devices = {
    m4.id = "JXPZJDT-W4KXCTZ-YK4F4WM-ANXSJCX-CZBSXW3-4I3KB6E-6MKWTBZ-V76FGAN";
    thunk.id = "HKORQ6A-ZS5DC3F-ZRLRFIR-RB6MGHQ-PNQLUNW-R3ME6PH-PXVPWUY-RKB66Q6";
    # The WSL2 Arch box
    mgfbjuv98.id = "LADJ4EP-OR4NOB5-6JWMPI5-VNONVCY-2YHITBT-RDJMUL6-WK2473U-7SBLWAO";
    iphone.id = "5ADNFHF-YDKPQGQ-PXVVCGZ-3YKXTA2-SH7GYEQ-OCKGIPO-GQHENJ3-2262SQV";
  };

  known = lib.filterAttrs (_: device: device.id != null) devices;
in
{
  services.syncthing = {
    enable = true;
    settings = {
      options = {
        # Syncthing's defaults, set explicitly: Home Manager only writes the
        # options listed here, so leaving one out would keep the old value
        # (false) on machines that ran the tailnet-only config.
        localAnnounceEnabled = true;
        globalAnnounceEnabled = true;
        relaysEnabled = true;
        natEnabled = true;
        # No usage reports.
        urAccepted = -1;
      };

      devices = lib.mapAttrs (_: device: {
        inherit (device) id;
        addresses = [ "dynamic" ];
      }) known;

      folders.notes = {
        path = "${config.home.homeDirectory}/notes";
        devices = lib.attrNames known;
        # The file watcher (on by default) catches changes as they happen, so
        # the full rescan, a walk of every file, runs once a day instead of
        # every hour.
        fsWatcherEnabled = true;
        rescanIntervalS = 86400;
        # Keeps old copies of changed and deleted files in .stversions:
        # one per hour for a day, one per day for a month, then one a week
        # up to maxAge.
        versioning = {
          type = "staggered";
          params.maxAge = toString (90 * 24 * 60 * 60);
        };
        # Not synced. `(?d)` lets Syncthing delete the file when the
        # directory that holds it is deleted on another machine.
        ignorePatterns = [
          "(?d).DS_Store"
          # Emacs lock links, auto-saves and backups
          ".#*"
          "#*#"
          "*~"
          # SQLite's rollback journal (sioyek's shared.db). It exists only
          # while a write runs; a synced copy would corrupt the database.
          "*.db-journal"
          # Elfeed writes its index here, then renames it to index
          "index.tmp"
          # The old Obsidian vault settings
          ".obsidian"
        ];
      };
    };
  };
}
