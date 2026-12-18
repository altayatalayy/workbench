{
  config,
  lib,
  pkgs,
  ...
}:
let
  trusted = lib.filterAttrs (_: project: project.direnv.trust) config.projects;
  directories = builtins.toJSON (builtins.attrNames trusted);

  # direnv cleans ~/ paths and loses the trailing slash that excludes sibling prefixes.
  render = pkgs.writeShellScript "direnv-dotfiles" ''
    target="$1/.config/direnv"
    mkdir --parents "$target" || exit 1
    cp ${./dotfiles/.config/direnv/direnvrc} "$target/direnvrc" || exit 1
    ${lib.getExe pkgs.jq} --raw-output '
      map(env.HOME + "/" + . + "/") | "[whitelist]\nprefix = \(.)"
    ' <<<${lib.escapeShellArg directories} >"$target/direnv.toml"
  '';
in
{
  options.projects = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options.direnv.trust = lib.mkEnableOption "automatic .envrc execution under this directory";
      }
    );
  };

  config = {
    errors = lib.optional (
      trusted != { } && !config.programs.direnv
    ) "Enable programs.direnv to trust project directories.";

    programs.shell = lib.mkIf config.programs.direnv true;
    packages = lib.mkIf config.programs.direnv [
      pkgs.direnv
      pkgs.nix-direnv
    ];
    dotfiles.direnv = lib.mkIf config.programs.direnv (
      lib.mkDefault (if trusted == { } then ./dotfiles else render)
    );
  };
}
