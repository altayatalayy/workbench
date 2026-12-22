{
  framework,
  pkgs,
  platform,
}:
let
  inherit (pkgs) lib;
  hook = name: after: {
    inherit after;
    profiles.default.environment.NAME = name;
    script = ./fixtures/hook.sh;
  };

  build =
    settings:
    (framework.lib.mkWorkbench {
      modules = builtins.attrValues framework.profiles ++ [
        {
          inherit platform;
          directories = [ "projects/example" ];
        }
        settings
      ];
    }).packages.${pkgs.stdenv.hostPlatform.system}.default;
in
pkgs.linkFarm "workbench-test-generations" {
  online = build { programs.recall.enable = false; };

  initial = build {
    hooks = lib.mkForce {
      first = hook "first" [ ];
      second = hook "second" [ "first" ];
    };
  };

  changed = build {
    programs.recall.enable = false;
    programs.docker.enable = false;
    programs.netbird.enable = false;
    programs.security-updates.enable = false;
    directories = [ "projects/changed" ];
    systemd.user.packages = lib.mkForce [
      (pkgs.writeTextDir "lib/systemd/user/tmux.socket" "# changed")
      (pkgs.writeTextDir "lib/systemd/user/tmux.service" "# changed")
    ];
    hooks = lib.mkForce {
      first = hook "first" [ ];
      third = hook "third" [ "first" ];
    };
  };
}
