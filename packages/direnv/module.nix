{
  config,
  lib,
  pkgs,
  ...
}:
let
  trusted = lib.unique config.programs.direnv.trustedDirectories;
in
{
  options.programs.direnv.trustedDirectories = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = "Home-relative directories whose .envrc files run without approval.";
  };

  config = lib.mkIf config.programs.direnv.enable {
    directories = trusted;
    programs.shell.enable = true;
    packages = [
      pkgs.direnv
      pkgs.nix-direnv
    ];
    dotfiles.direnv = lib.mkDefault ./dotfiles;

    checks = lib.mkIf (trusted != [ ]) [
      ''
        settings="$HOME/.config/direnv/direnv.toml"
        [[ ! -e $settings && ! -L $settings ]] \
            || [[ $(readlink "$settings") == */workbench/* ]] \
            || fail "Move $settings to overrides/ or remove it."
      ''
    ];

    hooks.direnv = lib.mkIf (trusted != [ ]) {
      script = ./lifecycle.sh;
      runtimeInputs = [
        pkgs.jq
        pkgs.stow
      ];
      profiles.default.environment.TRUSTED = builtins.toJSON trusted;
    };
  };
}
