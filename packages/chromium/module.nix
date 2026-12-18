{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.programs.chromium) enable defaultBrowser;
in
{
  options.programs.chromium.defaultBrowser = lib.mkEnableOption "Chromium as the default browser";

  config = lib.mkIf enable {
    supportedPlatforms.chromium = [ "ubuntu-26.04" ];
    apt.packages = [ "snapd" ];
    hooks.chromium = {
      script = ./lifecycle.sh;
      runtimeInputs = lib.optional defaultBrowser pkgs.xdg-utils;
      runtimeEnv.DEFAULT_BROWSER = lib.boolToString defaultBrowser;
    };
  };
}
