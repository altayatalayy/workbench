{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption types;
  inherit (config) groups;
  identifier = types.strMatching "[a-zA-Z][a-zA-Z0-9_-]*";
  package = types.strMatching "[a-z0-9][a-z0-9+.-]+";
  snaps = config.snap.packages;
  call = name: args: lib.optionalString (args != [ ]) "${name} ${lib.escapeShellArgs args}";

  list =
    type:
    mkOption {
      type = types.listOf type;
      default = [ ];
      apply = lib.unique;
    };

  validateNames =
    label: type: values:
    let
      invalid = lib.filter (key: !type.check key) (builtins.attrNames values);
    in
    lib.optional (invalid != [ ]) "Invalid ${label}: ${lib.concatStringsSep ", " invalid}";
in
{
  imports = [
    ./apt.nix
    ./systemd.nix
    ./files.nix
  ];

  options = {
    systemPackages = list package;
    snap.packages = list (types.strMatching "[a-z0-9]+(-[a-z0-9]+)*");
    groups = list (types.strMatching "[a-z_][a-z0-9_-]*");
    checks = mkOption {
      type = types.listOf types.str;
      internal = true;
      description = "Commands that fail when apply cannot install a declared resource.";
    };
    systemScript = mkOption {
      type = types.lines;
      internal = true;
    };
  };

  config = {
    _module.args.systemOptions = {
      inherit
        list
        validateNames
        call
        identifier
        package
        ;
    };
    systemPackages = lib.mkIf (snaps != [ ]) [ "snapd" ];

    checks = lib.mkBefore [
      "check_platform ${config.platform} ${pkgs.stdenv.hostPlatform.uname.processor}"
      "require_tools sudo"
    ];

    systemScript = ''
      ${builtins.readFile ./host.sh}
      ${lib.optionalString (snaps != [ ]) (builtins.readFile ./snap.sh)}

      # Report every conflict instead of stopping at the first.
      check_system() {
          local failed=0
          ${lib.concatMapStringsSep "\n" (check: "(${check}) || failed=1") config.checks}
          return "$failed"
      }

      install_system() {
          install_system_packages
          ${call "enable_units" config.systemd.system.units}
          ${call "join_groups" groups}
          ${call "install_snaps" snaps}
      }
    '';
  };
}
