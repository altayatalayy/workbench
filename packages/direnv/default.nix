{ pkgs, lifecycleHook, ... }:
with pkgs;
[
  direnv
  nix-direnv

  (lifecycleHook {
    name = "direnv";
    script = ./lifecycle.sh;
  })
]
