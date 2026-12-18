{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.programs.fonts {
    packages = with pkgs; [
      nerd-fonts.hack
    ];
  };
}
