{
  config,
  lib,
  pkgs,
  fragments,
  ...
}:
let
  git = fragments.compose {
    name = "git";
    settings = config.programs.git;
    defaults = [ ./dotfiles/.config/git/defaults.config ];
    entry = "config";
    render = files: pkgs.writeText "config" (lib.generators.toGitINI { include.path = files; });
    files.".config/git/ignore" = ./dotfiles/.config/git/ignore;
  };
in
{
  options.programs.git = git.options;

  config = lib.mkIf config.programs.git.enable {
    packages = [
      pkgs.git
      pkgs.git-lfs
      pkgs.delta
    ];
    dotfiles.git = git.package;
  };
}
