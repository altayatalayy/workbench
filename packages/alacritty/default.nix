{ pkgs, lifecycleHook, ... }:
with pkgs;
[
  alacritty

  (lifecycleHook {
    name = "alacritty";
    script = ./lifecycle.sh;
  })
]
