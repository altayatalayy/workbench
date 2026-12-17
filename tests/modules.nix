{ pkgs, framework }:
let
  inherit (framework) profiles evaluate;
  profile = definition: evaluate { modules = [ definition ]; };
  minimal = profile profiles.minimal;
  developer = profile profiles.developer;
  desktop = profile profiles.desktop;
  infrastructure = profile profiles.infrastructure;
  id = "12345678-1234-1234-1234-123456789abc";

  custom = evaluate {
    modules = [
      profiles.infrastructure
      profiles.minimal
      {
        programs.utilities = false;
        dotfiles.git = "private/dotfiles";
        dotfiles.zsh = null;
        github.tokenId = id;
        netbird.setupKeyId = id;
        hooks.client = {
          script = ./fixtures/client.sh;
          after = [ "netbird" ];
          secrets.CLIENT_TOKEN = id;
        };
      }
    ];
  };

  rejected = module: !(builtins.tryEval (profile module).order).success;
  hook = after: {
    script = ./fixtures/client.sh;
    inherit after;
  };
  bundle = custom.outputs.packages.${pkgs.stdenv.hostPlatform.system}.default;
in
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
assert infrastructure.config.programs.secrets && infrastructure.order == [ ];
assert custom.dotfiles.git == "private/dotfiles" && !(custom.dotfiles ? zsh);
assert !custom.config.programs.utilities;
assert
  custom.order == [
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
  github.tokenId = id;
};
assert rejected { projects."/absolute" = null; };
assert rejected { projects."../escape" = null; };
assert rejected { projects."work/*" = null; };
assert rejected {
  programs.git = true;
  projects.work = "../outside";
};
assert rejected { projects.work = "work.config"; };
assert rejected {
  programs.netbird = true;
  netbird.setupKeyId = id;
};
assert rejected { github.tokenId = "plain-text"; };
pkgs.runCommand "workbench-module-test" { } ''
  export WORKBENCH="$TMPDIR/profile"
  mkdir -p "$WORKBENCH/bin"
  cat >"$WORKBENCH/bin/workbench-secret" <<'STUB'
  #!${pkgs.runtimeShell}
  [[ $1 == ${id} && $BWS_ACCESS_TOKEN == machine ]] || exit 1
  echo client-value
  STUB
  chmod +x "$WORKBENCH/bin/workbench-secret"

  export PATH="$WORKBENCH/bin:$PATH"
  cat >"$WORKBENCH/bin/sudo" <<'STUB'
  #!${pkgs.runtimeShell}
  [[ -z $BWS_ACCESS_TOKEN && -z $NETBIRD_SETUP_KEY ]] || exit 1
  [[ $* == 'netbird up --setup-key-file /dev/stdin' ]] || exit 1
  [[ $(cat) == client-value ]]
  STUB
  chmod +x "$WORKBENCH/bin/sudo"
  ln -s "$WORKBENCH/bin/sudo" "$WORKBENCH/bin/netbird"

  netbird=${bundle}/share/workbench/lifecycle/netbird
  BWS_ACCESS_TOKEN=machine "$netbird" install || exit 1
  "$netbird" update || exit 1
  "$netbird" clean || exit 1

  client=${bundle}/share/workbench/lifecycle/client
  BWS_ACCESS_TOKEN=machine "$client" install || exit 1
  if "$client" update; then exit 1; fi
  "$client" clean || exit 1
  touch "$out"
''
