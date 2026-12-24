{
  framework,
  pkgs,
  platform,
  full,
}:
let
  inherit (pkgs) lib;

  hook = name: after: {
    inherit after;
    profiles.default.environment.NAME = name;
    script = ./fixtures/hook.sh;
  };

  service =
    name: duration:
    pkgs.writeTextDir "lib/systemd/user/${name}.service" ''
      [Service]
      ExecStart=/bin/sleep ${duration}
    '';

  source = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../bootstrap.sh
      ../lifecycle/common.sh
      ../templates
      ./common.sh
      ./desktop.py
      ./guest.sh
    ];
  };

  build =
    settings:
    framework.evaluate {
      modules =
        (
          if full then
            builtins.attrValues framework.profiles
          else
            [
              framework.modules.github
              framework.modules.tmux
            ]
        )
        ++ [
          {
            inherit platform;
            healthchecks.fixture.script = "[[ ! -e $HOME/broken ]] || fail 'Broken fixture.'";
          }
          # Their downloads take longer than the rest of the suite.
          {
            programs = lib.genAttrs [ "chromium" "claude" "codex" "copilot" ] (_: {
              enable = false;
            });
          }
          settings
        ];
    };

  initial = build {
    systemd.user.packages = [
      (service "kept" "infinity")
      (service "departing" "infinity")
    ];
    systemd.user.units = {
      "kept.service" = "default.target";
      "departing.service" = "default.target";
    };
    systemFiles."workbench-fixture".source = pkgs.writeText "fixture" "fixture";
    hooks.first = hook "first" [ ];
    hooks.second = hook "second" [ "first" ];
    programs.github.profiles.default.secrets.GH_TOKEN.keyring.name = "login";
    programs.direnv.enable = true;
    programs.direnv.trustedDirectories = [ "projects/example" ];
  };

  changed = build {
    systemd.user.packages = [ (service "kept" "1000000") ];
    systemd.user.units."kept.service" = "default.target";
    programs.github.enable = false;
    programs.recall.enable = false;
    programs.direnv.enable = false;
    programs.docker.enable = false;
    programs.netbird.enable = false;
    directories = [ "projects/changed" ];
    hooks.first = hook "first" [ ];
    hooks.third = hook "third" [ "first" ];
  };

in
pkgs.linkFarm "workbench-test-generations" (
  import ../vm/bundle.nix {
    inherit pkgs;
    evaluated = initial;
  }
  // {
    "guest.sh" = "${source}/tests/guest.sh";
    changed = changed.outputs.packages.default;
  }
)
