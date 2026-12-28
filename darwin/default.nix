{ config, ... }:

{
  imports = [ ./kanata.nix ];

  environment.systemPackages = [
  ];

  # Lets `chsh` accept nushell. The per-user profile path (not the store path)
  # is what to chsh to — a store path becomes a dead login shell the next time
  # `nh clean all` runs:
  #   chsh -s /etc/profiles/per-user/chrisaddy/bin/nu
  # Only the per-user profile path: listing pkgs.nushell here would add
  # /run/current-system/sw/bin/nu to /etc/shells without installing nushell
  # system-wide, i.e. a dead entry.
  environment.shells = [
    "/etc/profiles/per-user/chrisaddy/bin/nu"
    # Shells from outside nix-darwin that were in /etc/shells before.
    "/Users/chrisaddy/.cargo/bin/brush"
    "/opt/homebrew/bin/zsh"
  ];

  # Home Manager runs compinit with a cached dump (home/programs/zsh.nix);
  # nix-darwin's /etc/zshrc ran it a second time, with the slow security
  # check, on every shell start.
  programs.zsh.enableGlobalCompInit = false;

  # The stock macOS values. AeroSpace changed these, and nix-darwin does not
  # reset a default when its option is removed, so they are set back
  # explicitly. Each display has its own Spaces (needs a log out), and
  # Mission Control does not group windows by app.
  system.defaults.spaces.spans-displays = false;
  system.defaults.dock.expose-group-apps = false;
  # Auto-hide the menu bar. It slides in when the pointer touches the top
  # edge of the screen.
  system.defaults.NSGlobalDomain._HIHideMenuBar = true;
  # The user those per-user defaults are written for; activation runs as root.
  system.primaryUser = "chrisaddy";

  # Turn the Spotlight shortcuts back on: 64 (search, cmd-space) and 65
  # (Finder search window, cmd-alt-space). The AeroSpace launcher used to
  # turn them off.
  # This is not system.defaults.CustomUserPreferences, because that writes the
  # whole AppleSymbolicHotKeys dict and erases the other shortcut settings.
  # plutil -replace changes only these two keys. `defaults write -dict-add`
  # did the same until macOS 27, which refuses a nested dict there
  # ("Cannot nest composite types"). export/import goes through cfprefsd, so
  # no cached copy writes the old values back. activateSettings applies them
  # without a log out.
  system.activationScripts.postActivation.text = ''
    sudo -u ${config.system.primaryUser} sh -c '
      set -e
      plist=$(mktemp)
      trap "rm -f $plist" EXIT
      defaults export com.apple.symbolichotkeys "$plist"
      plutil -replace AppleSymbolicHotKeys.64 -xml "<dict><key>enabled</key><true/><key>value</key><dict><key>type</key><string>standard</string><key>parameters</key><array><integer>32</integer><integer>49</integer><integer>1048576</integer></array></dict></dict>" "$plist"
      plutil -replace AppleSymbolicHotKeys.65 -xml "<dict><key>enabled</key><true/><key>value</key><dict><key>type</key><string>standard</string><key>parameters</key><array><integer>32</integer><integer>49</integer><integer>1572864</integer></array></dict></dict>" "$plist"
      defaults import com.apple.symbolichotkeys "$plist"
    '
    sudo -u ${config.system.primaryUser} /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
  '';

  # Auto-upgrade nix package and the daemon service
  nix.enable = false;

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # Declare the primary user
  users.users.chrisaddy = {
    name = "chrisaddy";
    home = "/Users/chrisaddy";
  };

  # Set system state version
  system.stateVersion = 6;

  # Platform
  nixpkgs.hostPlatform = "aarch64-darwin";
}
