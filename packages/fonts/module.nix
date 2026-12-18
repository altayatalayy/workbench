{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.programs.fonts.enable {
    packages = with pkgs; [
      nerd-fonts.hack
    ];
  };
}
