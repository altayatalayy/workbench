{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
let
  policy = utils.program {
    name = "workbench-sudo-policy";
    runtimeInputs = [
      pkgs.diffutils
      pkgs.util-linux
    ];
    text = builtins.readFile ./policy.sh;
    strict = true;
  };
in
{
  config = lib.mkIf config.programs.passwordless-sudo.enable {
    errors = lib.optional (
      config.systemFiles ? "sudoers.d/99-workbench"
    ) "Passwordless sudo reserves /etc/sudoers.d/99-workbench.";

    hooks.passwordless-sudo = {
      script = ./lifecycle.sh;
      environment.SUDO_POLICY = lib.getExe policy;
    };
  };
}
