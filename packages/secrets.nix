pkgs: [
  pkgs.bitwarden-cli
  # LLVM 23 crashes optimizing bws 2.1.0 with its upstream release settings.
  (pkgs.bws.overrideAttrs (old: {
    env = old.env // {
      CARGO_PROFILE_RELEASE_LTO = "off";
      CARGO_PROFILE_RELEASE_OPT_LEVEL = "1";
      RUST_MIN_STACK = "33554432";
    };
  }))
]
