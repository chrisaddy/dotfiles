{
  pkgs,
  lib,
  bolt,
  ...
}:
let
  boltPackages = bolt.packages.${pkgs.stdenv.hostPlatform.system} or { };
in
{
  home.packages =
    with pkgs;
    [
      bend2
    ]
    # `bolt lsp` is Emacs's Bend server. Its wrapper puts the Bend it was built
    # with (which must be 2.0.38 or later) first on its own PATH, so the
    # checker it runs is that one, not the `bend` above. The flake has no
    # x86_64-darwin build.
    ++ lib.optional (boltPackages ? bolt) boltPackages.bolt;
}
