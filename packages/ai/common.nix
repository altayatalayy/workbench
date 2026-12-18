{
  name,
  instructions,
  script,
  installer,
}:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  settings = config.programs.${name};
  standards = config.programs.engineering-standards;
  useStandards = !(builtins.elem "AGENTS.md" settings.disabledConfig);
  sources =
    lib.optional (useStandards && standards.enable) standards.instructions
    ++ map builtins.readFile settings.extraConfig;
  content = lib.concatMapStringsSep "\n\n" (lib.removeSuffix "\n") sources + "\n";
in
{
  options.programs.${name} = {
    disabledConfig = lib.mkOption {
      type = lib.types.listOf (lib.types.enum [ "AGENTS.md" ]);
      default = [ ];
    };
    extraConfig = lib.mkOption {
      type = lib.types.listOf lib.types.path;
      default = [ ];
    };
  };

  config = lib.mkIf settings.enable {
    programs.engineering-standards.enable = lib.mkIf useStandards (lib.mkDefault true);
    dotfiles.${name} = lib.mkIf (sources != [ ]) (
      lib.mkDefault (pkgs.writeTextDir instructions content)
    );

    hooks.${name} = {
      profiles.default.environment.INSTALLER = "${pkgs.fetchurl installer}";
      script = builtins.readFile ./common.sh + builtins.readFile script;

      # The vendor installers and updaters call these tools.
      runtimeInputs = with pkgs; [
        bash
        curl
        findutils
        gawk
        gnugrep
        gnused
        gnutar
        gzip
        jq
        procps
        util-linux
        zstd
      ];
    };
  };
}
