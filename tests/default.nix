{
  pkgs,
  styleTools,
  framework,
}:
{
  modules = import ./modules.nix { inherit pkgs framework; };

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
            git.directories = {
              "client projects".config = "company.config";
              "client projects/team".config = "team.config";
              sandbox = { };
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
