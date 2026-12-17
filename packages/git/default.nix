{
  config,
  pkgs,
  lib,
  ...
}:
let
  mappings = lib.filterAttrs (_: file: file != null) config.projects;
  projects = pkgs.writeTextFile {
    name = "git-projects";
    destination = "/share/workbench/projects.config";
    text = lib.concatStrings (
      lib.mapAttrsToList (directory: file: ''
        [includeIf "gitdir:~/${directory}/"]
            path = "~/.config/git/${file}"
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
  dotfiles.git = lib.mkDefault "packages/git/dotfiles";
}
