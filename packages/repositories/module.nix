{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption types;
  inherit (config.programs.repositories) bare enable;

  url = types.strMatching "[a-zA-Z0-9][^[:space:]]*[/:][a-zA-Z0-9_][a-zA-Z0-9_.-]*" // {
    description = "Git URL";
  };

  name = lib.sources.urlToName;
  target = folder: url: lib.nameValuePair "${folder}/${name url}.git" url;
  repositories = lib.concatMapAttrs (folder: urls: lib.genAttrs' urls (target folder)) bare;
  clashes = lib.filterAttrs (_: urls: !lib.allUnique (map name urls)) bare;
in
{
  options.programs.repositories.bare = mkOption {
    type = types.attrsOf (types.listOf url);
    default = { };
    apply = lib.mapAttrs (_: lib.unique);
    description = "URLs to clone as bare repositories, by home-relative folder.";
  };

  config = lib.mkIf enable {
    programs.git.enable = true;
    directories = builtins.attrNames bare;
    errors = map (folder: "Several repositories in ${folder} have the same name.") (
      builtins.attrNames clashes
    );

    hooks.repositories = lib.mkIf (repositories != { }) {
      script = ''
        ${lib.toShellVar "repositories" repositories}
        ${builtins.readFile ./hook.sh}
      '';
      runtimeInputs = [ pkgs.git ];
    };
  };
}
