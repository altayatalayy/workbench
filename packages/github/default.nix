{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.github) tokenId;
  authenticated = pkgs.writeShellApplication {
    name = "gh";
    bashOptions = [ ];
    runtimeEnv.GITHUB_SECRET_ID = tokenId;
    text = ''
      gh=${lib.getExe pkgs.gh}
      ${builtins.readFile ./gh.sh}
    '';
  };
in
{
  programs.git = lib.mkDefault true;

  packages = [ pkgs.gh ] ++ lib.optional (tokenId != null) (lib.hiPrio authenticated);
}
