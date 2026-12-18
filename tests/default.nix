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
      consumer = framework.evaluate {
        modules = [
          framework.profiles.developer
          framework.profiles.desktop
          {
            git.extraConfig = [ "user.config" ];
            zsh.disabledConfig = [ "prompt.zsh" ];
            zsh.extraConfig = [ "personal.zsh" ];
            shell.extraConfig = [ "personal.sh" ];
            tmux.extraConfig = [ "personal.conf" ];
            alacritty.extraConfig = [ "personal.toml" ];

            projects = {
              "client projects".direnv.trust = true;
              "client projects".git.config = "company.config";
              "client projects/team".git.config = "team.config";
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
        groups = pkgs.linkFarm "test-dotfiles" {
          inherit (consumer.dotfiles)
            git
            neovim
            zsh
            alacritty
            ;
        };
        bundle = consumer.outputs.packages.${pkgs.stdenv.hostPlatform.system}.default;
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
