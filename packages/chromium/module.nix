{
  config,
  lib,
  pkgs,
  platforms,
  ...
}:
let
  inherit (config.programs.chromium) enable defaultBrowser;
in
{
  options.programs.chromium.defaultBrowser = lib.mkEnableOption "Chromium as the default browser";

  config = lib.mkIf enable {
    supportedPlatforms.chromium = platforms.ubuntu;
    ubuntu.snap.packages = [ "chromium" ];
    hooks.chromium = lib.mkIf defaultBrowser {
      script = ./lifecycle.sh;
      runtimeInputs = [ pkgs.xdg-utils ];
    };
  };
}
