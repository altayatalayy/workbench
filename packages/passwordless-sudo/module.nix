{
  config,
  lib,
  pkgs,
  ...
}:
let
  policy = pkgs.writeShellApplication {
    name = "workbench-sudo-policy";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.diffutils
      pkgs.util-linux
    ];
    text = builtins.readFile ./policy.sh;
  };
in
{
  config = lib.mkIf config.programs.passwordless-sudo.enable {
    errors = lib.optional (
      config.systemFiles ? "sudoers.d/99-workbench"
    ) "Passwordless sudo reserves /etc/sudoers.d/99-workbench.";

    hooks.passwordless-sudo = {
      script = ./lifecycle.sh;
      profiles.default.environment.SUDO_POLICY = lib.getExe policy;
    };
  };
}
