{
  fragments,
  config,
  pkgs,
  lib,
  ...
}:
let
  dotfiles = fragments.compose {
    name = "shell";
    settings = config.shell;
    entry = "env.sh";
    defaults = [
      ./dotfiles/.config/shell/defaults.sh
    ];
    files.".config/environment.d/99-workbench.conf" =
      ./dotfiles/.config/environment.d/99-workbench.conf;
    render =
      files:
      pkgs.writeText "env.sh" (
        lib.concatMapStrings (file: ''
          . "$HOME/.config/shell/${file}" || return 1
        '') files
      );
  };
in
{
  options.shell = dotfiles.options;

  config = lib.mkIf config.programs.shell {
    packages = with pkgs; [
      curl
      xz
      openssh
      gnupg
      (lib.lowPrio ncurses)

      ripgrep
      jq
    ];
    dotfiles.shell = dotfiles.package;
  };
}
