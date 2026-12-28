# Build fixes for nixpkgs packages. Remove each one when nixpkgs builds the
# package again.
final: prev: {
  # Clang 23 makes -Wincompatible-pointer-types an error. Zig's C bootstrap
  # (zig2.c) passes uintptr_t * where it wants uint64_t *, so the build
  # stops. Make it a warning again. libghostty-vt, which devenv needs, gets
  # this Zig through callPackage, so the fix must be here and not in a
  # package override.
  zig_0_16 = prev.zig_0_16.overrideAttrs (old: {
    env = old.env // {
      NIX_CFLAGS_COMPILE = "-Wno-error=incompatible-pointer-types";
    };
  });

  # kanata 1.13 speaks the protocol of driver 8.0.0 only (darwin/kanata.nix),
  # but nixpkgs' karabiner-dk source stops at 6.6.0, so the 8.0.0 .pkg is
  # missing. Take the source from the v8.0.0 tag.
  karabiner-dk = prev.karabiner-dk.overrideAttrs (old: {
    sourceVersion = "8.0.0";
    src = old.src.override {
      tag = "v8.0.0";
      hash = "sha256-wjm2E3WzZVYn/IyjquN4Iae8uu20GQmr3AjpBnKdwEY=";
    };
  });

  # devenv builds its own Nix 2.35 fork on top of
  # nixVersions.nixComponents_git. That scope uses libgit2 2.0, whose API the
  # 2.35 fork does not compile against. Give the scope the default libgit2
  # (1.9) again.
  devenv = prev.devenv.override {
    nixVersions = prev.nixVersions // {
      nixComponents_git = prev.nixVersions.nixComponents_git.overrideScope (
        _: _: { inherit (prev) libgit2; }
      );
    };
  };
}
