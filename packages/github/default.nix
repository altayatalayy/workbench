{
  config,
  lib,
  pkgs,
  secrets,
  ...
}:
let
  inherit (config.programs.github) enable profiles;
  tokens = config.programs.github.secrets;
in
{
  options.programs.github = {
    secrets = secrets.option;
    profiles = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
    };
  };

  config = lib.mkMerge [
    {
      errors =
        lib.optional (tokens != { } && !enable) "Enable GitHub for authentication."
        ++ lib.concatMap (name: lib.optional (!(tokens ? ${name})) "Unknown profile ${name}.") (
          lib.attrValues profiles
        );
    }
    (lib.mkIf enable (
      {
        directories = builtins.attrNames profiles;
        programs.git.enable = true;
      }
      // secrets.withSecrets {
        package = pkgs.gh;
        profiles = tokens;
        variable = "GH_TOKEN";
        skip = ''
          [[ -n $GH_TOKEN || -n $GITHUB_TOKEN ]] && exec "$program" "$@"
          case $1 in
              --version | version | help | --help) exec "$program" "$@" ;;
              auth) [[ $2 == git-credential ]] || exec "$program" "$@" ;;
          esac
        '';
        select = import ./profile.nix {
          inherit lib profiles;
        };
      }
    ))
  ];
}
