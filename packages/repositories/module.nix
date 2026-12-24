{
  config,
  lib,
  pkgs,
  utils,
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

  backupName = url: "repository-${lib.replaceStrings [ "." ] [ "-" ] (name url)}";
  backupNames = map backupName (lib.concatLists (builtins.attrValues bare));

  # Each repository has its own backup, so that one failure does not affect the others.
  backup =
    path: url:
    lib.nameValuePair (backupName url) {
      scripts = {
        save = builtins.readFile ./save.sh + utils.call "save_repository" [ path ];
        restore = builtins.readFile ./restore.sh + utils.call "restore_repository" [ path ];
        runtimeInputs = with pkgs; [
          git
          git-lfs
          gnused
        ];
      };
    };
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
    errors = lib.optional (
      !lib.allUnique backupNames
    ) "Repositories need different names: ${lib.concatStringsSep ", " backupNames}";
    backups = lib.mapAttrs' backup repositories;

    hooks.repositories = lib.mkIf (repositories != { }) {
      script = ''
        ${lib.toShellVar "repositories" repositories}
        ${builtins.readFile ./hook.sh}
      '';
      runtimeInputs = [ pkgs.git ];
    };
  };
}
