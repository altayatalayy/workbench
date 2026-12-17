{ pkgs, inputs, ... }:
let
  recall = inputs.recall.packages.${pkgs.stdenv.hostPlatform.system};
in
{
  ubuntu.packages = [ "gjs" ];

  hooks.recall = {
    script = ./lifecycle.sh;
    runtimeInputs = [
      recall.install
      recall.uninstall
    ];
  };
}
