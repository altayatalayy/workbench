{
  config,
  lib,
  pkgs,
  secretOptions,
  ...
}:
{
  options.programs.github.profiles = secretOptions.profiles "github";

  config = lib.mkIf config.programs.github.enable {
    programs.git.enable = true;
    packages = [ pkgs.gh ];
    wrappers.github = {
      package = pkgs.gh;
      # Explicit tokens, help and native login bypass profiles. Git credential requests use them.
      passthrough = {
        variables = [
          "GH_TOKEN"
          "GITHUB_TOKEN"
          "GH_ENTERPRISE_TOKEN"
          "GITHUB_ENTERPRISE_TOKEN"
        ];
        arguments = [
          [ "--help" ]
          [ "help" ]
          [ "--version" ]
          [ "version" ]
          [ "auth" ]
        ];
        except = [
          [
            "auth"
            "git-credential"
          ]
        ];
      };
    };
  };
}
