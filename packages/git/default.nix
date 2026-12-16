{ pkgs, lifecycleHook, ... }:
with pkgs;
[
  git
  git-lfs
  gh

  (lifecycleHook {
    name = "git";
    script = ./lifecycle.sh;
  })
]
