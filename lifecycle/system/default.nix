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
  call = name: args: lib.optionalString (args != [ ]) "${name} ${lib.escapeShellArgs args}";

  list =
    description: type:
    mkOption {
      inherit description;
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
    ./files.nix
    ./systemd.nix
    ./ubuntu.nix
  ];

  options = {
    groups = list "System groups that the user joins." (types.strMatching "[a-z_][a-z0-9_-]*");
    checks = mkOption {
      type = types.listOf types.str;
      internal = true;
      description = "Commands that fail when apply cannot install a declared resource.";
    };
    systemScript = mkOption {
      type = types.lines;
      internal = true;
      description = "Functions that check and install the system resources.";
    };
  };

  config = {
    _module.args.systemOptions = {
      inherit
        list
        validateNames
        call
        identifier
        ;
    };

    checks = lib.mkBefore [
      "check_platform ${config.platform} ${pkgs.stdenv.hostPlatform.uname.processor}"
      "require_tools sudo"
    ];

    systemScript = ''
      ${builtins.readFile ./host.sh}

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
      }
    '';
  };
}
