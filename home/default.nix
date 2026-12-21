# Home Manager entry point. `roles` (from mkHome in flake.nix, or the
# extraSpecialArgs of a NixOS/nix-darwin host) picks the role modules in
# ./roles. base is always on; the others add to it:
#
# - dev: editors and language toolchains, no AI tools (exe.dev VMs).
# - workstation: the heavy toolchain, nushell and Syncthing. Needs dev.
# - desktop: GUI apps, the window manager and its bars.
# - hyperprior: Chris's own layer: his editor configs, the AI agents, his
#   work CLIs and scripts. Needs dev. Without it, Emacs and Neovim are
#   plain and there are no AI tools.
#
# A server (the io hosts) has no roles beyond base.
{
  lib,
  pkgs,
  roles,
  windowsProfile,
  ...
}:
let
  known = [
    "dev"
    "workstation"
    "desktop"
    "hyperprior"
  ];
  unknown = lib.subtractLists known roles;
in
{
  imports = [ ./roles/base.nix ] ++ map (role: ./roles + "/${role}.nix") (lib.intersectLists known roles);

  assertions = [
    {
      assertion = unknown == [ ];
      message = "Unknown Home Manager roles: ${toString unknown}. Known: ${toString known}.";
    }
    {
      assertion = lib.elem "workstation" roles -> lib.elem "dev" roles;
      message = "The workstation role needs the dev role.";
    }
    {
      assertion = lib.elem "hyperprior" roles -> lib.elem "dev" roles;
      message = "The hyperprior role needs the dev role.";
    }
  ];

  # Modules that only change detail (emacs.nix) read this instead
  # of the role list. WSL has no desktop role, but WSLg shows GUI frames.
  _module.args.gui = lib.elem "desktop" roles || windowsProfile != null;

  # For details inside role and program modules (`hasRole "hyperprior"`).
  # It cannot pick imports; only home/default.nix does that.
  _module.args.hasRole = role: lib.elem role roles;

  # WSLg: Nix GTK does not search /usr/share/icons, so give it a cursor
  # theme. WSL has no accessibility bus; NO_AT_BRIDGE stops GTK asking.
  home.pointerCursor = lib.mkIf (windowsProfile != null) {
    enable = true;
    package = pkgs.adwaita-icon-theme;
    name = "Adwaita";
    size = 24;
    gtk.enable = true;
  };
  home.sessionVariables = lib.mkIf (windowsProfile != null) { NO_AT_BRIDGE = "1"; };
}
