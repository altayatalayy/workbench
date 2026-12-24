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
    settings = config.programs.shell;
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
  options.programs.shell = dotfiles.options;

  config = lib.mkIf config.programs.shell.enable {
    # Nix's SSH client warns about the GSSAPI setting in Ubuntu's /etc/ssh/ssh_config.
    ubuntu.apt.packages = [ "openssh-client" ];

    packages = with pkgs; [
      curl
      xz
      gnupg
      (lib.lowPrio ncurses)

      ripgrep
      jq
    ];
    dotfiles.shell = dotfiles.package;
  };
}
