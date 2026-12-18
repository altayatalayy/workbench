{
  lib,
  config,
  pkgs,
  inputs,
  ...
}:
let
  recall = inputs.recall.packages.${pkgs.stdenv.hostPlatform.system};
in
{
  config = lib.mkIf config.programs.recall.enable {
    ubuntu.packages = [ "gjs" ];

    hooks.recall = {
      script = ./lifecycle.sh;
      runtimeInputs = [
        recall.install
        recall.uninstall
      ];
    };
  };
}
