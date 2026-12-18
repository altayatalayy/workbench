{
  fragments,
  config,
  pkgs,
  lib,
  ...
}:
let
  dotfiles = fragments.compose {
    name = "zsh";
    settings = config.programs.zsh;
    entry = ".zshrc";
    defaults = [
      ./dotfiles/.config/zsh/history.zsh
      ./dotfiles/.config/zsh/aliases.zsh
      ./dotfiles/.config/zsh/integrations.zsh
      ./dotfiles/.config/zsh/completion.zsh
      ./dotfiles/.config/zsh/prompt.zsh
      ./dotfiles/.config/zsh/bindings.zsh
    ];
    files.".zshenv" = ./dotfiles/.zshenv;
    render =
      files:
      pkgs.writeText "zshrc" (
        lib.concatMapStrings (file: ''
          source "$ZDOTDIR/${file}" || return 1
        '') files
        + builtins.readFile ./plugins.zsh
      );
  };
in
{
  options.programs.zsh = dotfiles.options;

  config = lib.mkIf config.programs.zsh.enable {
    programs.shell.enable = true;

    packages = with pkgs; [
      zsh
      zsh-autosuggestions
      zsh-syntax-highlighting
      fzf
    ];
    dotfiles.zsh = dotfiles.package;
  };
}
