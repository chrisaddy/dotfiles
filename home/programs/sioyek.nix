# sioyek, the PDF reader of the desktop role (Macs and thunk).
#
# sioyek keeps two SQLite databases. local.db maps each file path on this
# machine to the file's checksum, so it stays in sioyek's data directory.
# shared.db holds bookmarks, highlights, marks and the last position of each
# book, all keyed by checksum, so it goes into ~/notes and Syncthing shares
# it (home/programs/syncthing.nix). The same PDF then opens at the same page
# on every machine, wherever the file is.
#
# SQLite does not merge: two machines that write shared.db while Syncthing
# is offline make a conflict copy, and one side's changes are lost. Close
# sioyek on one machine before you read on another.
#
# The nvim plugin in home/users/hyperprior/neovim.nix reads the same file.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  sharedDb = "${config.home.homeDirectory}/notes/sioyek/shared.db";
  # sioyek's own data directory, where shared.db was before.
  dataDir =
    if pkgs.stdenv.hostPlatform.isDarwin then
      "${config.home.homeDirectory}/Library/Application Support/sioyek"
    else
      "${config.home.homeDirectory}/.local/share/sioyek";
in
{
  home.packages = [ pkgs.sioyek ];

  # sioyek reads ~/.config/sioyek/prefs_user.config on macOS and Linux. It
  # does not expand `~`, so the path is absolute.
  xdg.configFile."sioyek/prefs_user.config".text = ''
    shared_database_path ${sharedDb}
  '';

  # Make the directory, and move an existing shared.db into it once. A
  # shared.db that is already in ~/notes (from another machine) wins.
  home.activation.sioyekSharedDb = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p "$(dirname "${sharedDb}")"
    if [ ! -e "${sharedDb}" ] && [ -e "${dataDir}/shared.db" ]; then
      run cp "${dataDir}/shared.db" "${sharedDb}"
    fi
  '';
}
