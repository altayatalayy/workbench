{ pkgs, lifecycleHook, ... }:
with pkgs;
[
  ripgrep
  jq

  (lifecycleHook {
    name = "shell";
    script = ./lifecycle.sh;
  })
]
