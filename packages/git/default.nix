{
  config,
  pkgs,
  lib,
  ...
}:
let
  mappings = lib.filterAttrs (_: entry: entry.config != null) config.git.directories;
  projects = pkgs.writeTextFile {
    name = "git-projects";
    destination = "/share/workbench/projects.config";
    text = lib.concatStrings (
      lib.mapAttrsToList (directory: entry: ''
        [includeIf "gitdir:~/${directory}/"]
            path = "~/.config/git/${entry.config}"
      '') mappings
    );
  };
in
{
  packages = [
    pkgs.git
    pkgs.git-lfs
  ]
  ++ lib.optional (mappings != { }) projects;
  dotfiles.git = lib.mkDefault ./dotfiles;
}
