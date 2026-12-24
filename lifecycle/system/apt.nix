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
  inherit (systemOptions) identifier;
  architecture = platforms.systems.${pkgs.stdenv.hostPlatform.system}.debianArchitecture;

  # Each file lists its content first, then older contents that apply may replace.
  repositoryFiles =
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

      # An Ubuntu upgrade leaves the source of the previous release behind.
      sources = map (name: render platforms.releases.${name}) platforms.ubuntu;
    in
    [
      {
        target = "/etc/apt/keyrings/${name}.asc";
        contents = [ key ];
      }
      {
        target = "/etc/apt/sources.list.d/${name}.sources";
        contents = lib.unique ([ (render platform) ] ++ sources);
      }
    ];
  files = lib.concatLists (lib.mapAttrsToList repositoryFiles config.apt.repositories);
  checkFile = file: systemOptions.call "check_apt_file" ([ file.target ] ++ file.contents);
  installFile =
    file:
    systemOptions.call "install_apt_file" [
      file.target
      (builtins.head file.contents)
    ];
in
{
  options.apt.repositories = mkOption {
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

  config = lib.mkIf (platform.packageManager == "apt") {
    errors = systemOptions.validateNames "APT repositories" identifier config.apt.repositories;

    checks = map checkFile files;

    systemScript = ''
      ${builtins.readFile ./apt.sh}

      install_system_packages() {
          # APT needs the system trust store before contacting HTTPS repositories.
          install_missing ca-certificates
          ${lib.concatMapStringsSep "\n" installFile files}
          ${systemOptions.call "install_missing" config.systemPackages}
      }
    '';
  };
}
