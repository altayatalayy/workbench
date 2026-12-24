{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  source = inputs.engineering-standards.outPath;
in
{
  # Global instruction files live outside the tree containing the linked guides.
  options.programs.engineering-standards.instructions = lib.mkOption {
    type = lib.types.str;
    internal = true;
    description = "Shared agent instructions with absolute links to the guides.";
    readOnly = true;
    default = builtins.replaceStrings [ "](./" ] [ "](${source}/" ] (
      builtins.readFile "${source}/AGENTS.md"
    );
  };

  config = lib.mkIf config.programs.engineering-standards.enable {
    packages = [
      (pkgs.linkFarm "engineering-standards" {
        "share/engineering-standards" = source;
      })
    ];
  };
}
