# Build fixes for nixpkgs packages. Remove each one when nixpkgs builds the
# package again.
_: prev: {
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
}
