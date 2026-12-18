{
  lib,
  config,
  pkgs,
  secrets,
  ...
}:
let
  hooks = lib.attrValues config.hooks;
  needsToken = config.runtimeSecrets != [ ] || lib.any (hook: hook.secrets != { }) hooks;
in
{
  config = lib.mkMerge [
    {
      errors = lib.optional (
        needsToken && !config.programs.bws
      ) "Enable programs.bws for BWS authentication.";
    }
    (lib.mkIf config.programs.bws {
      packages = [
        pkgs.bitwarden-cli
        pkgs.libsecret
        secrets.bws
      ];
    })
  ];
}
