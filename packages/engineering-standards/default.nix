{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  settings = config.programs.engineering-standards;
in
{
  options.programs.engineering-standards.text = lib.mkOption {
    type = lib.types.str;
    default = builtins.readFile "${inputs.engineering-standards}/coding-guidelines.md";
    description = "Shared instructions for enabled coding agents.";
  };

  config = lib.mkIf settings.enable {
    dotfiles.engineering-standards = lib.mkDefault (
      pkgs.writeTextDir ".config/engineering-standards/coding-guidelines.md" settings.text
    );
  };
}
