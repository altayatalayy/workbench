{
  config,
  lib,
  pkgs,
  secrets,
  ...
}:
{
  programs.git = lib.mkDefault true;
}
// secrets.withSecrets {
  package = pkgs.gh;
  profiles = config.git.github.secrets;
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
    inherit (config.git) directories;
  };
}
