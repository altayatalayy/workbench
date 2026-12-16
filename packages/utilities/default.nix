{ pkgs, lifecycleHook, ... }:
with pkgs;
[
  wget
  unzip

  wl-clipboard
  xclip

  htop
  btop
  iftop
  nethogs

  (lifecycleHook {
    name = "utilities";
    script = ./lifecycle.sh;
  })
]
