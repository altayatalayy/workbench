{
  config,
  lib,
  pkgs,
  fragments,
  ...
}:
let
  inherit (lib) mkOption types;
  validFile = file: file != "config" && file != "projects.config";
  mappings = lib.filterAttrs (_: project: project.git.config != null) config.projects;
  projects = lib.mapAttrs' (
    directory: project:
    lib.nameValuePair "includeIf.gitdir:~/${directory}/" { path = project.git.config; }
  ) mappings;
  gitFile = file: settings: pkgs.writeText file (lib.generators.toGitINI settings);

  git = fragments.compose {
    name = "git";
    settings = config.git;
    defaults = [ ./dotfiles/.config/git/defaults.config ];
    entry = "config";
    render =
      files:
      gitFile "config" {
        include.path = files ++ lib.optional (mappings != { }) "projects.config";
      };
    files = {
      ".config/git/ignore" = ./dotfiles/.config/git/ignore;
    }
    // lib.optionalAttrs (mappings != { }) {
      ".config/git/projects.config" = gitFile "projects.config" projects;
    };
  };
in
{
  options.git = git.options;
  options.projects = mkOption {
    type = types.attrsOf (
      types.submodule {
        options.git.config = mkOption {
          type = types.nullOr (types.addCheck fragments.filename validFile);
          default = null;
        };
      }
    );
  };

  config = {
    errors = lib.optional (
      mappings != { } && !config.programs.git
    ) "Enable programs.git for project Git configurations.";

    packages = lib.mkIf config.programs.git [
      pkgs.git
      pkgs.git-lfs
    ];
    dotfiles.git = lib.mkIf config.programs.git git.package;
  };
}
