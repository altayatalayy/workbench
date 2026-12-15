pkgs: {
  style =
    pkgs.runCommand "workbench-style"
      {
        nativeBuildInputs = with pkgs; [
          nixfmt
          deadnix
          shfmt
          shellcheck
          stylua
          zsh
        ];
      }
      ''
        cd ${../.} || exit 1
        bash tests/style.sh || exit 1
        touch "$out"
      '';

  dotfiles = pkgs.runCommand "workbench-stow-test" { nativeBuildInputs = [ pkgs.stow ]; } ''
    cd ${../.} || exit 1
    bash tests/dotfiles.sh || exit 1
    touch "$out"
  '';
}
