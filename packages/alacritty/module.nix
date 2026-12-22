{
  fragments,
  config,
  pkgs,
  lib,
  ...
}:
let
  dotfiles = fragments.compose {
    name = "alacritty";
    settings = config.programs.alacritty;
    entry = "alacritty.toml";
    defaults = [
      ./dotfiles/.config/alacritty/rose-pine.toml
      ./dotfiles/.config/alacritty/defaults.toml
    ]
    ++ lib.optional config.programs.recall.enable ./dotfiles/.config/alacritty/recall.toml;
    render =
      files:
      (pkgs.formats.toml { }).generate "alacritty.toml" {
        general.import = map (file: "~/.config/alacritty/${file}") files;
      };
  };
in
{
  options.programs.alacritty = dotfiles.options;

  config = lib.mkIf config.programs.alacritty.enable {
    programs.zsh.enable = true;
    programs.recall.enable = lib.mkDefault true;
    programs.fonts.enable = true;
    programs.graphics.enable = lib.mkDefault true;

    packages = with pkgs; [
      alacritty
    ];
    dotfiles.alacritty = dotfiles.package;
  };
}
