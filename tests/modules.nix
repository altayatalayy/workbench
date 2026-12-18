{ pkgs, framework }:
let
  inherit (framework) profiles evaluate;
  profile = definition: evaluate { modules = [ definition ]; };
  minimal = profile profiles.minimal;
  developer = profile profiles.developer;
  desktop = profile profiles.desktop;
  infrastructure = profile profiles.infrastructure;
  id = "12345678-1234-1234-1234-123456789abc";

  work = {
    inherit id;
    account = "company";
  };

  custom = evaluate {
    modules = [
      profiles.infrastructure
      profiles.minimal
      {
        programs.utilities = false;
        dotfiles.git = ./fixtures;
        dotfiles.zsh = null;
        projects = {
          "client projects".git.profile = "work";
          "client projects/home".git.profile = "personal";
        };
        git.github.secrets = {
          inherit work;
          personal = {
            account = "private";
            id = "11111111-1111-1111-1111-111111111111";
          };
        };
        netbird.secrets.default = work // {
          id = "22222222-2222-2222-2222-222222222222";
        };
        hooks.client = {
          script = ./fixtures/client.sh;
          after = [ "netbird" ];
          secrets.CLIENT_TOKEN = work;
        };
      }
    ];
  };

  rejected = module: !(builtins.tryEval (profile module).order).success;
  invalidZsh =
    settings:
    let
      evaluated = profile { zsh = settings; };
    in
    !(builtins.tryEval (builtins.deepSeq evaluated.config.zsh true)).success;

  invalidPath =
    path:
    rejected {
      programs.git = true;
      projects.${path} = { };
    };
  hook = after: {
    script = ./fixtures/client.sh;
    inherit after;
  };
  inherit (pkgs.stdenv.hostPlatform) system;
  fallback = profile {
    imports = [ profiles.infrastructure ];
    git.github.secrets.default = work;
  };
in
assert (profile framework.modules.codex).order == [ "codex" ];
assert
  (profile {
    programs.tmux = true;
    dotfiles.tmux = null;
  }).order == [ ];
assert desktop.config.programs.recall;
assert rejected { projects.work.direnv.trust = true; };
assert rejected { projects.work.git.profile = "unknown"; };
assert minimal.order == [ ];
assert
  minimal.config.ubuntu == {
    dockerKey = null;
    netbirdKey = null;
    packages = [ ];
  };
assert developer.config.ubuntu.dockerKey != null;
assert builtins.elem "docker-ce" developer.config.ubuntu.packages;
assert desktop.config.ubuntu.packages == [ "gjs" ];
assert infrastructure.config.ubuntu.netbirdKey != null;
assert infrastructure.config.ubuntu.packages == [ "netbird" ];
assert minimal.config.programs.zsh && !minimal.config.programs.docker;
assert developer.config.programs.docker && developer.dotfiles ? neovim;
assert !developer.config.programs.netbird;
assert desktop.dotfiles ? alacritty && !desktop.config.programs.docker;
assert infrastructure.config.programs.bws && infrastructure.order == [ ];
assert !(infrastructure.outputs.apps.${system} ? secret);
assert fallback.order == [ "bws" ];
assert custom.dotfiles.git == ./fixtures && !(custom.dotfiles ? zsh);
assert !custom.config.programs.utilities;
assert
  custom.order == [
    "bws"
    "netbird"
    "client"
  ];
assert rejected { hooks.a = hook [ "missing" ]; };
assert rejected {
  hooks.a = hook [ "b" ];
  hooks.b = hook [ "a" ];
};
assert rejected {
  programs.github = true;
  git.github.secrets.default = work;
};
assert rejected {
  imports = [ profiles.infrastructure ];
  git.github.secrets.default.id = id;
};
assert rejected {
  imports = [ profiles.infrastructure ];
  git.github.secrets.default = work // {
    id = "plain-text";
  };
};
assert invalidZsh { extraConfig = [ "../outside" ]; };
assert invalidZsh { extraConfig = [ "history.zsh" ]; };
assert invalidZsh { disabledConfig = [ "unknown.zsh" ]; };
assert invalidPath "/absolute";
assert invalidPath "../escape";
assert invalidPath "work/*";
assert rejected {
  programs.git = true;
  projects.work.git.config = "../outside";
};
assert rejected { projects.work.git.config = "work.config"; };
assert rejected {
  programs.netbird = true;
  netbird.secrets.default = work;
};
pkgs.runCommand "workbench-module-test"
  {
    nativeBuildInputs = [ pkgs.util-linux ];
    githubId = id;
    bundle = custom.outputs.packages.${system}.default;
    fallback = fallback.outputs.packages.${system}.default;
    provision = custom.outputs.apps.${system}.secret.program;
  }
  ''
    cd ${../.} || exit 1
    bash tests/secrets.sh || exit 1
    touch "$out"
  ''
