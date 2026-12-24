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
    (framework.evaluate {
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
            directories = [ "projects/example" ];
            programs.backup.profiles.default.secrets.RESTIC_PASSWORD.fixture = "backup";
            secretProviders.fixture = {
              type = lib.types.str;
              resolve = name: {
                inherit name;
                get = [
                  "/bin/cat"
                  "/home/ubuntu/${name}.secret"
                ];
                store = [ "/bin/false" ];
              };
            };
          }
          settings
        ];
    }).outputs;

  initial = build {
    systemd.user.packages = [
      (service "kept" "infinity")
      (service "departing" "infinity")
    ];
    systemd.user.units = {
      "kept.service" = "default.target";
      "departing.service" = "default.target";
    };
    hooks.first = hook "first" [ ];
    hooks.second = hook "second" [ "first" ];
    programs.github.profiles.default.secrets.GH_TOKEN.fixture = "login";
  };

  changed = build {
    systemd.user.packages = [ (service "kept" "1000000") ];
    systemd.user.units."kept.service" = "default.target";
    programs.github.enable = false;
    programs.recall.enable = false;
    programs.docker.enable = false;
    programs.netbird.enable = false;
    directories = [ "projects/changed" ];
    hooks.first = hook "first" [ ];
    hooks.third = hook "third" [ "first" ];
  };

in
pkgs.linkFarm "workbench-test-generations" {
  "guest.sh" = "${source}/tests/guest.sh";
  initial = initial.packages.default;
  changed = changed.packages.default;
  "bin/apply" = initial.apps.apply.program;
  "bin/check" = initial.apps.check.program;
  "bin/uninstall" = initial.apps.uninstall.program;
  "bin/fc-match" = lib.getExe' pkgs.fontconfig "fc-match";
  "fonts.conf" = "${pkgs.fontconfig.out}/etc/fonts/fonts.conf";
}
