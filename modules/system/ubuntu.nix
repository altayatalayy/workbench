{
  config,
  lib,
  pkgs,
  platform,
  platforms,
  utils,
  ...
}:
let
  inherit (lib) mkOption types;
  inherit (utils) call identifier list;
  inherit (config.ubuntu) apt snap;
  architecture = platforms.systems.${pkgs.stdenv.hostPlatform.system}.debianArchitecture;

  repository = types.submodule {
    options = {
      key.url = mkOption {
        type = types.str;
        description = "Address of the public signing key.";
      };
      key.hash = mkOption {
        type = types.str;
        description = "Hash of the signing key.";
      };
      source = mkOption {
        type = types.path;
        description = "Source file. It can use @codename@ and @architecture@.";
      };
    };
  };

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
  files = lib.concatLists (lib.mapAttrsToList repositoryFiles apt.repositories);
  checkFile = file: call "check_apt_file" ([ file.target ] ++ file.contents);
  installFile =
    file:
    call "install_apt_file" [
      file.target
      (builtins.head file.contents)
    ];
in
{
  options.ubuntu = {
    apt.packages = list "Packages to install with APT when they are missing." (
      types.strMatching "[a-z0-9][a-z0-9+.-]+"
    );
    apt.repositories = mkOption {
      type = types.attrsOf repository;
      default = { };
      description = "Signed APT repositories by name.";
    };
    snap.packages = list "Snaps to install when they are missing." (
      types.strMatching "[a-z0-9]+(-[a-z0-9]+)*"
    );
  };

  config = lib.mkIf (platform.distribution == "ubuntu") {
    ubuntu.apt.packages = lib.mkIf (snap.packages != [ ]) [ "snapd" ];
    errors = utils.validateNames "APT repositories" identifier apt.repositories;
    lifecycle = {
      checks = map checkFile files;
      script = ''
        ${builtins.readFile ./apt.sh}
        ${lib.optionalString (snap.packages != [ ]) (builtins.readFile ./snap.sh)}

        install_system_packages() {
            # APT needs the system trust store before contacting HTTPS repositories.
            install_missing ca-certificates
            ${lib.concatMapStringsSep "\n" installFile files}
            ${call "install_missing" apt.packages}
            ${call "install_snaps" snap.packages}
        }
      '';
    };
  };
}
