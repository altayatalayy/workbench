{ pkgs, lifecycleHook, ... }:
with pkgs;
[
  nerd-fonts.hack

  (lifecycleHook {
    name = "fonts";
    script = ./lifecycle.sh;
  })
]
