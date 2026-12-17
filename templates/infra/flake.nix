{
  inputs.workbench.url = "github:altayatalayy/workbench";

  outputs =
    { workbench, ... }:
    workbench.lib.mkWorkbench {
      modules = [
        workbench.profiles.minimal
        workbench.profiles.infrastructure
        ./user.nix
      ];
    };
}
