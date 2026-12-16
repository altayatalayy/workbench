{
  pkgs,
  inputs,
  lifecycleHook,
}:
let
  recall = inputs.recall.packages.${pkgs.stdenv.hostPlatform.system};
in
[
  (lifecycleHook {
    name = "recall";
    script = ./lifecycle.sh;
    runtimeInputs = [
      recall.install
      recall.uninstall
    ];
  })
]
