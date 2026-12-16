{ pkgs, styleTools }: {
  style = pkgs.runCommand "workbench-style" { nativeBuildInputs = styleTools; } ''
    cd ${../.} || exit 1
    HOME="$TMPDIR" bash tests/style.sh || exit 1
    touch "$out"
  '';

  dotfiles = pkgs.runCommand "workbench-stow-test" { nativeBuildInputs = [ pkgs.stow ]; } ''
    cd ${../.} || exit 1
    bash tests/dotfiles.sh || exit 1
    touch "$out"
  '';

  hooks = pkgs.runCommand "workbench-hook-test" { } ''
    cd ${../.} || exit 1
    bash tests/hooks.sh || exit 1
    touch "$out"
  '';
}
