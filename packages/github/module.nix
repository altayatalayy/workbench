{
  config,
  lib,
  pkgs,
  secretOptions,
  ...
}:
{
  options.programs.github.profiles = secretOptions.profiles "github";

  config = lib.mkIf config.programs.github.enable {
    programs.git.enable = true;
    packages = [ pkgs.gh ];
    wrappers.github.package = pkgs.gh;
  };
}
