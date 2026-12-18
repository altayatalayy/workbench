{
  config,
  lib,
  pkgs,
  secrets,
  ...
}:
let
  profiles = config.git.github.secrets;
  checkProfile =
    project:
    let
      name = project.git.profile;
    in
    lib.optional (name != null && !(profiles ? ${name})) "Unknown GitHub profile ${name}.";
in
{
  options.git.github.secrets = secrets.option;
  options.projects = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options.git.profile = lib.mkOption {
          type = lib.types.nullOr (lib.types.strMatching "[a-zA-Z][a-zA-Z0-9_-]*");
          default = null;
        };
      }
    );
  };

  config = lib.mkMerge [
    {
      errors =
        lib.optional (
          profiles != { } && !config.programs.github
        ) "Enable programs.github for GitHub authentication."
        ++ lib.concatMap checkProfile (lib.attrValues config.projects);
    }
    (lib.mkIf config.programs.github (
      {
        programs.git = true;
      }
      // secrets.withSecrets {
        package = pkgs.gh;
        inherit profiles;
        variable = "GH_TOKEN";
        skip = ''
          [[ -n $GH_TOKEN || -n $GITHUB_TOKEN ]] && exec "$program" "$@"
          case $1 in
              --version | version | help | --help) exec "$program" "$@" ;;
              auth) [[ $2 == git-credential ]] || exec "$program" "$@" ;;
          esac
        '';
        select = import ../git/profile.nix {
          inherit lib;
          inherit (config) projects;
        };
      }
    ))
  ];
}
