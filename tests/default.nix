{
  pkgs,
  styleTools,
  inputs,
}:
let
  base = import ../lib {
    inputs = inputs // {
      engineering-standards.outPath = ./fixtures/standards;
    };
  };

  inherit (pkgs) lib;
  framework = base // {
    evaluate = base.evaluate pkgs.stdenv.hostPlatform.system;
  };
  ubuntu =
    full:
    pkgs.linkFarm "workbench-ubuntu-tests" (
      lib.genAttrs framework.platforms.ubuntu (
        platform:
        import ./ubuntu.nix {
          inherit
            framework
            pkgs
            platform
            full
            ;
        }
      )
    );
  secrets = import ./secrets.nix { inherit framework pkgs; };
  hooks = import ../lifecycle/hook.nix {
    inherit (secrets.custom) config;
    inherit pkgs;
  };

  run =
    name: files: attrs:
    let
      source = lib.fileset.toSource {
        root = ../.;
        fileset = lib.fileset.unions [
          (./. + "/${name}.sh")
          ./common.sh
          ../lifecycle/common.sh
          files
        ];
      };
    in
    pkgs.runCommand "workbench-${name}-test" attrs ''
      cd ${source} || exit 1
      HOME="$TMPDIR" bash tests/${name}.sh || exit 1
      touch "$out"
    '';

  composed = framework.lib.mkWorkbench {
    dependencies = {
      client = pkgs.writeShellScriptBin "example" "echo hello";
      watch = pkgs.writeText "example.path" "[Path]\nPathChanged=/tmp/example";
    };
    modules = [
      ./fixtures/personal/module.nix
      (framework.lib.discoverPackages ./fixtures/work/packages)
      {
        programs.git.enable = false;
        programs.example.enable = true;
      }
    ];
  };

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
      }
    ];
  };
in
{
  ubuntu = ubuntu false;
  ubuntu-full = ubuntu true;
  modules = import ./modules.nix { inherit pkgs framework secrets; };

  backups = run "backup" lib.fileset.empty (
    let
      profile = framework.evaluate {
        modules = [
          framework.modules.recall
          {
            programs.backup.profiles.default.secrets.RESTIC_PASSWORD.fixture = "backup";
            secretProviders.fixture = {
              type = lib.types.str;
              resolve = name: {
                inherit name;
                get = [ "${pkgs.writeShellScript "password" ''printf '%s' "$PASSWORD"''}" ];
              };
            };
            backups.notes.paths = [
              "my notes"
              "todo"
            ];
            backups.broken = {
              save = "[[ -z \${BREAK_SAVE:-} ]]";
              restore = "exit 1";
            };
          }
        ];
      };
      inherit (profile.outputs) apps;
    in
    {
      nativeBuildInputs = [
        pkgs.jq
        pkgs.sqlite
        pkgs.util-linux
      ];
      backup = apps.backup.program;
      restore = apps.restore.program;
    }
  );

  passwordless-sudo = run "passwordless-sudo" ../packages/passwordless-sudo {
    nativeBuildInputs = [ pkgs.util-linux ];
    inherit
      (framework.evaluate {
        modules = [
          framework.modules.passwordless-sudo
          { programs.security-updates.enable = false; }
        ];
      })
      generation
      ;
  };

  files = run "files" ../lifecycle/system { };
  composition =
    pkgs.runCommand "workbench-composition"
      {
        bundle = composed.packages.${pkgs.stdenv.hostPlatform.system}.default;
      }
      ''
        "$bundle/bin/example" > "$out"
        test ! -e "$bundle/bin/git"
      '';

  style = run "style" ../. { nativeBuildInputs = styleTools; };
  dotfiles = run "dotfiles" ../lifecycle (
    {
      nativeBuildInputs = [ pkgs.stow ];
    }
    // import ./dotfiles.nix { inherit pkgs; }
  );
  hooks = run "hooks" ./fixtures/vendor.sh (
    {
      nativeBuildInputs = [
        pkgs.direnv
        pkgs.jq
        pkgs.stow
      ];
    }
    // import ./hooks.nix { inherit framework lib; }
  );

  configurations = run "configurations" (lib.fileset.union ../lifecycle ./fixtures) {
    nativeBuildInputs = [
      pkgs.stow
      pkgs.taplo
      pkgs.util-linux
    ];
    bundle = consumer.outputs.packages.default;
  };

  secrets = run "secrets" lib.fileset.empty {
    nativeBuildInputs = [ pkgs.util-linux ];
    clientId = secrets.id;
    inherit (secrets) setupId;
    bundle = secrets.custom.outputs.packages.default;
    fallback = secrets.fallback.outputs.packages.default;
    provision = secrets.custom.outputs.apps.secret.program;
    inherit (hooks.scripts) client netbird;
  };
}
