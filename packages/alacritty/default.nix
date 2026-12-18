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
    settings = config.alacritty;
    entry = "alacritty.toml";
    defaults = [
      ./dotfiles/.config/alacritty/rose-pine.toml
      ./dotfiles/.config/alacritty/defaults.toml
    ];
    render =
      files:
      (pkgs.formats.toml { }).generate "alacritty.toml" {
        general.import = map (file: "~/.config/alacritty/${file}") files;
      };
  };
in
{
  options.alacritty = dotfiles.options;

  config = lib.mkIf config.programs.alacritty {
    programs.zsh = true;
    programs.recall = true;
    programs.fonts = true;

    packages = with pkgs; [
      alacritty
    ];
    dotfiles.alacritty = dotfiles.package;
  };
}
