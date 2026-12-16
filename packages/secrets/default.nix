{ pkgs, lifecycleHook, ... }:
let
  unfreePkgs = import pkgs.path {
    inherit (pkgs.stdenv.hostPlatform) system;
    config.allowUnfreePredicate = pkg: pkgs.lib.getName pkg == "bws";
  };

  # LLVM 23 crashes optimizing bws 2.1.0 with its upstream release settings.
  bws = unfreePkgs.bws.overrideAttrs (old: {
    env = old.env // {
      CARGO_PROFILE_RELEASE_LTO = "off";
      CARGO_PROFILE_RELEASE_OPT_LEVEL = "1";
      RUST_MIN_STACK = "33554432";
    };
  });
in
[
  pkgs.bitwarden-cli
  pkgs.libsecret
  bws

  (lifecycleHook {
    name = "secrets";
    script = ./lifecycle.sh;
  })
]
