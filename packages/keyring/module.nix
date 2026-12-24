{
  config,
  lib,
  pkgs,
  secretOptions,
  ...
}:
let
  tool = secretOptions.command {
    name = "workbench-keyring";
    runtimeInputs = [ pkgs.libsecret ];
    text = builtins.readFile ./keyring.sh;
  };
  command = action: name: [
    (lib.getExe tool)
    action
    name
  ];
in
{
  config = {
    packages = lib.optional config.programs.keyring.enable pkgs.libsecret;
    secretProviders.keyring = {
      type = lib.types.submodule {
        options.name = lib.mkOption {
          type = lib.types.strMatching "[a-zA-Z][a-zA-Z0-9_.-]*";
          description = "Name of the keyring entry.";
        };
      };
      resolve =
        { name, ... }:
        {
          inherit name;
          get = command "get" name;
          store = command "store" name;
        };
    };
  };
}
