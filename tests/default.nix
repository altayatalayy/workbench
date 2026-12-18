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
            programs.claude.disabledConfig = [ "AGENTS.md" ];
            programs.claude.extraConfig = [ ./fixtures/personal.md ];
            programs.copilot.extraConfig = [
              ./fixtures/personal.md
              ./fixtures/team.md
            ];

            programs.git.extraConfig = [ "user.config" ];
            programs.zsh.disabledConfig = [ "prompt.zsh" ];
            programs.zsh.extraConfig = [ "personal.zsh" ];
            programs.shell.extraConfig = [ "personal.sh" ];
            programs.tmux.extraConfig = [ "personal.conf" ];
            programs.alacritty.extraConfig = [ "personal.toml" ];

            programs.direnv.trustedDirectories = [ "client projects" ];
            directories = [
              "client projects/team"
              "sandbox"
            ];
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
