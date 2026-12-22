{
  config,
  lib,
  pkgs,
  platform,
  platforms,
  systemOptions,
  ...
}:
let
  inherit (lib) mkOption types;
  inherit (config) apt;
  identifier = types.strMatching "[a-zA-Z][a-zA-Z0-9_-]*";
  architecture = platforms.systems.${pkgs.stdenv.hostPlatform.system}.debianArchitecture;

  checkRepo =
    name: repo:
    let
      key = pkgs.fetchurl repo.key;
      template = builtins.readFile repo.source;
      render =
        release:
        pkgs.replaceVars repo.source (
          lib.filterAttrs (key: _: lib.hasInfix "@${key}@" template) {
            inherit architecture;
            inherit (release) codename;
          }
        );

      # Only an exact source from another supported release may be replaced.
      sources = map (name: render platforms.releases.${name}) platforms.ubuntu;
      candidates = lib.unique ([ (render platform) ] ++ sources);
    in
    "check_repo ${name} ${key} ${lib.escapeShellArgs candidates}";
in
{
  options.apt = {
    conflicts = systemOptions.list systemOptions.package;
    repositories = mkOption {
      type = types.attrsOf (
        types.submodule {
          options = {
            key.url = mkOption { type = types.str; };
            key.hash = mkOption { type = types.str; };
            source = mkOption { type = types.path; };
          };
        }
      );
      default = { };
    };

    afterInstall = mkOption {
      type = types.lines;
      default = "";
    };
  };

  config = lib.mkIf (platform.packageManager == "apt") {
    errors = systemOptions.validateNames "APT repositories" identifier apt.repositories;

    preflight = lib.mkBefore (
      [ "require_tools dpkg-query" ]
      ++ lib.optional (apt.conflicts != [ ]) (systemOptions.call "check_conflicts" apt.conflicts)
      ++ lib.mapAttrsToList checkRepo apt.repositories
    );

    systemScript = ''
      ${builtins.readFile ./apt.sh}

      install_system_packages() {
          install_repositories
          ${systemOptions.call "install_missing" config.systemPackages}
          ${apt.afterInstall}
      }
    '';
  };
}
