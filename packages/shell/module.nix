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

    # Ubuntu's ~/.profile puts ~/.local/bin before the Workbench profile. An old tmux there
    # could then talk to a server from another version.
    preflight = ''
      hidden=()
      for program in "$next"/bin/*; do
          program=''${program##*/}
          [[ ! -e $HOME/.local/bin/$program ]] || hidden+=("$program")
      done
      ((''${#hidden[@]} == 0)) \
          || fail 'Remove these programs from ~/.local/bin. They hide the Workbench versions:' \
              "''${hidden[*]}"
    '';
  };
}
