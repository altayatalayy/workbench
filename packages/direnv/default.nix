{
  config,
  lib,
  pkgs,
  ...
}:
let
  trusted = lib.unique config.programs.direnv.trustedDirectories;

  # direnv cleans ~/ paths and loses the trailing slash that excludes sibling prefixes.
  render = pkgs.writeShellScript "direnv-dotfiles" ''
    target="$1/.config/direnv"
    mkdir --parents "$target" || exit 1
    cp ${./dotfiles/.config/direnv/direnvrc} "$target/direnvrc" || exit 1
    ${lib.getExe pkgs.jq} --raw-output '
      map(env.HOME + "/" + . + "/") | "[whitelist]\nprefix = \(.)"
    ' <<<${lib.escapeShellArg (builtins.toJSON trusted)} >"$target/direnv.toml"
  '';
in
{
  options.programs.direnv.trustedDirectories = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
  };

  config = lib.mkIf config.programs.direnv.enable {
    directories = trusted;
    programs.shell.enable = true;
    packages = [
      pkgs.direnv
      pkgs.nix-direnv
    ];
    dotfiles.direnv = lib.mkDefault (if trusted == [ ] then ./dotfiles else render);
  };
}
