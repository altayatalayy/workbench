{
  pkgs,
  styleTools,
  inputs,
}:
let
  framework = import ../lib {
    inputs = inputs // {
      engineering-standards.outPath = ./fixtures/standards;
    };
  };

  inherit (pkgs) lib;
  inherit (pkgs.stdenv.hostPlatform) system;
  secrets = import ./secrets.nix { inherit framework; };

  run =
    name: files: attrs:
    let
      source = lib.fileset.toSource {
        root = ../.;
        fileset = lib.fileset.unions (
          [
            (./. + "/${name}.sh")
            ./common.sh
            ../lifecycle/common.sh
          ]
          ++ files
        );
      };
    in
    pkgs.runCommand "workbench-${name}-test" attrs ''
      cd ${source} || exit 1
      HOME="$TMPDIR" bash tests/${name}.sh || exit 1
      touch "$out"
    '';

  dotfiles = [
    ../lifecycle/conflicts.sh
    ../lifecycle/directories.sh
    ../lifecycle/dotfiles.sh
  ];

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
        ];
      }
    ];
  };

in
{
  modules = import ./modules.nix { inherit pkgs framework secrets; };

  style = run "style" [ ../. ] { nativeBuildInputs = styleTools; };
  dotfiles = run "dotfiles" dotfiles { nativeBuildInputs = [ pkgs.stow ]; };

  configurations =
    run "configurations"
      (
        dotfiles
        ++ [
          ./fixtures/personal.md
          ./fixtures/team.md
        ]
      )
      {
        nativeBuildInputs = [
          pkgs.stow
          pkgs.taplo
        ];
        bundle = consumer.outputs.packages.${system}.default;
      };

  hooks = run "hooks" [ ../lifecycle/hooks.sh ] (
    import ./hooks.nix { inherit framework lib system; }
  );

  secrets = run "secrets" [ ] {
    nativeBuildInputs = [ pkgs.util-linux ];
    githubId = secrets.id;
    bundle = secrets.custom.outputs.packages.${system}.default;
    fallback = secrets.fallback.outputs.packages.${system}.default;
    provision = secrets.custom.outputs.apps.${system}.secret.program;
  };
}
