{
  pkgs,
  styleTools,
  framework,
}:
{
  modules = import ./modules.nix { inherit pkgs framework; };

  secrets = pkgs.runCommand "workbench-secret-test" { nativeBuildInputs = [ pkgs.jq ]; } ''
    cd ${../.} || exit 1
    bash tests/secrets.sh || exit 1
    touch "$out"
  '';

  style = pkgs.runCommand "workbench-style" { nativeBuildInputs = styleTools; } ''
    cd ${../.} || exit 1
    HOME="$TMPDIR" bash tests/style.sh || exit 1
    touch "$out"
  '';

  dotfiles =
    let
      consumer = framework.lib.mkWorkbench {
        modules = [
          framework.modules.git
          {
            dotfiles.personal = "dotfiles";
            projects = {
              "client projects" = "company.config";
              "client projects/team" = "team.config";
              sandbox = null;
            };
          }
        ];
      };
    in
    pkgs.runCommand "workbench-stow-test"
      {
        nativeBuildInputs = [
          pkgs.stow
          pkgs.git
        ];
        bundle = consumer.packages.${pkgs.stdenv.hostPlatform.system}.default;
      }
      ''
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
