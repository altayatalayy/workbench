{ pkgs, framework }:
let
  inherit (framework) profiles evaluate;
  profile = definition: evaluate { modules = [ definition ]; };
  minimal = profile profiles.minimal;
  developer = profile profiles.developer;
  codex = profile framework.modules.codex;
  desktop = profile profiles.desktop;
  integrations = profile profiles.integrations;
  id = "12345678-1234-1234-1234-123456789abc";

  work.bws = {
    inherit id;
    account = "company";
  };

  custom = evaluate {
    modules = [
      profiles.integrations
      profiles.minimal
      {
        programs.utilities.enable = false;
        dotfiles.git = ./fixtures;
        dotfiles.zsh = null;
        programs.github.profiles = {
          "client projects" = "work";
          "client projects/home" = "personal";
        };
        programs.github.secrets = {
          inherit work;
          personal.keyring = "github-personal";
        };
        programs.netbird.secrets.default.bws = work.bws // {
          id = "22222222-2222-2222-2222-222222222222";
        };
        hooks.client = {
          script = ./fixtures/client.sh;
          after = [ "netbird" ];
          secrets.CLIENT_TOKEN = work;
          secrets.MIRROR_TOKEN.bws = {
            inherit id;
            account = "mirror";
          };
          secrets.LOCAL_TOKEN.keyring = "github-personal";
        };
      }
    ];
  };

  rejected = module: !(builtins.tryEval (profile module).order).success;
  invalidZsh =
    settings:
    let
      evaluated = profile { programs.zsh = settings; };
    in
    !(builtins.tryEval (builtins.deepSeq evaluated.config.programs.zsh true)).success;

  invalidPath =
    path:
    rejected {
      directories = [ path ];
    };
  hook = after: {
    script = ./fixtures/client.sh;
    inherit after;
  };
  inherit (pkgs.stdenv.hostPlatform) system;
  fallback = profile {
    imports = [ profiles.integrations ];
    programs.github.secrets.default = work;
  };
in
assert codex.order == [ "codex" ];
assert builtins.attrNames codex.dotfiles == [ "codex" ];
assert codex.config.programs.engineering-standards.enable;
assert
  (profile {
    imports = [ framework.modules.codex ];
    programs.codex.disabledConfig = [ "AGENTS.md" ];
  }).dotfiles == { };
assert
  (profile {
    imports = [ framework.modules.codex ];
    programs.engineering-standards.enable = false;
  }).dotfiles == { };
assert
  (profile {
    programs.tmux.enable = true;
    dotfiles.tmux = null;
  }).order == [ ];
assert desktop.config.programs.recall.enable;
assert builtins.elem "client projects" custom.config.directories;
assert rejected { programs.github.profiles.work = "unknown"; };
assert minimal.order == [ ];
assert
  minimal.config.ubuntu == {
    dockerKey = null;
    netbirdKey = null;
    packages = [ ];
  };
assert developer.config.ubuntu.dockerKey != null;
assert builtins.elem "docker-ce" developer.config.ubuntu.packages;
assert builtins.elem "gjs" desktop.config.ubuntu.packages;
assert builtins.elem "snapd" desktop.config.ubuntu.packages;
assert desktop.config.programs.chromium.defaultBrowser;
assert
  !(
    (profile {
      imports = [ profiles.desktop ];
      programs.chromium.enable = false;
    }).config.hooks
      ? chromium
  );
assert integrations.config.ubuntu.netbirdKey != null;
assert integrations.config.ubuntu.packages == [ "netbird" ];
assert minimal.config.programs.zsh.enable && !minimal.config.programs.docker.enable;
assert developer.config.programs.docker.enable && developer.dotfiles ? neovim;
assert !developer.config.programs.netbird.enable;
assert desktop.dotfiles ? alacritty && !desktop.config.programs.docker.enable;
assert integrations.config.programs.bws.enable && integrations.order == [ ];
assert !(integrations.outputs.apps.${system} ? secret);
assert fallback.order == [ "secret-bws" ];
assert custom.dotfiles.git == ./fixtures && !(custom.dotfiles ? zsh);
assert !custom.config.programs.utilities.enable;
assert builtins.elem "secret-keyring" custom.order;
assert pkgs.lib.last custom.order == "client";
assert
  pkgs.lib.remove "secret-keyring" custom.order == [
    "secret-bws"
    "netbird"
    "client"
  ];
assert rejected { hooks.a = hook [ "missing" ]; };
assert rejected {
  hooks.a = hook [ "b" ];
  hooks.b = hook [ "a" ];
};
assert rejected {
  programs.github.enable = true;
  programs.github.secrets.default = work;
};
assert rejected {
  imports = [ profiles.integrations ];
  programs.github.secrets.default.id = id;
};
assert rejected {
  imports = [ profiles.integrations ];
  programs.github.secrets.default.bws = work.bws // {
    id = "plain-text";
  };
};
assert rejected {
  imports = [ profiles.integrations ];
  programs.github.secrets.default = work // {
    keyring = "ambiguous";
  };
};
assert rejected {
  programs.github.enable = true;
  programs.github.secrets.default.keyring = "../unsafe";
};
assert
  (profile {
    programs.github.enable = true;
    programs.github.secrets.default.keyring = "gh";
  }).order == [ "secret-keyring" ];
assert invalidZsh { extraConfig = [ "../outside" ]; };
assert invalidZsh { extraConfig = [ "history.zsh" ]; };
assert invalidZsh { disabledConfig = [ "unknown.zsh" ]; };
assert invalidPath "/absolute";
assert invalidPath "../escape";
assert invalidPath "work/*";
assert rejected {
  programs.netbird.enable = true;
  programs.netbird.secrets.default = work;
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
