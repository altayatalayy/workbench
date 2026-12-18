{
  name,
  instructions,
  script,
}:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  standards = config.programs.engineering-standards;
in
{
  config = lib.mkIf config.programs.${name}.enable {
    programs.engineering-standards.enable = lib.mkDefault true;
    dotfiles.${name} = lib.mkIf standards.enable (
      lib.mkDefault (pkgs.writeTextDir instructions standards.text)
    );

    hooks.${name} = {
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
