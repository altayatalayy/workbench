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
      ./dotfiles/.config/zsh/bindings.zsh
      ./dotfiles/.config/zsh/completion.zsh
      ./dotfiles/.config/zsh/integrations.zsh
      ./dotfiles/.config/zsh/prompt.zsh
    ];
    files = {
      ".zshenv" = ./dotfiles/.zshenv;
      ".config/zsh/plugins.zsh" = ./dotfiles/.config/zsh/plugins.zsh;
    };
    render =
      files:
      pkgs.writeText "zshrc" (
        lib.concatMapStrings (file: ''
          source "$ZDOTDIR/${file}" || return 1
        '') (files ++ [ "plugins.zsh" ])
      );
  };
in
{
  options.programs.zsh = dotfiles.options;

  config = lib.mkIf config.programs.zsh.enable {
    programs.shell.enable = true;

    backups.zsh.paths = [ ".local/share/zsh" ];

    packages = with pkgs; [
      zsh
      zsh-autosuggestions
      zsh-completions
      zsh-fzf-tab
      zsh-syntax-highlighting
      zsh-vi-mode
      fzf
    ];
    dotfiles.zsh = dotfiles.package;
  };
}
