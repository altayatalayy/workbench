{ lib, pkgs }:
let
  inherit (lib) mkOption types;

  # Stow rejects absolute source symlinks. Materialize regular files in one group.
  group =
    name: files:
    pkgs.runCommand "workbench-${name}-dotfiles" { } (
      lib.concatMapAttrsStringSep "\n" (target: source: ''
        install -D --mode=0444 ${source} "$out"/${lib.escapeShellArg target}
      '') files
    );

  filename = types.strMatching "[a-zA-Z0-9_][-a-zA-Z0-9_.]*";
in
{
  inherit filename;

  compose =
    {
      name,
      settings,
      defaults,
      entry,
      render,
      files ? { },
    }:
    let
      names = map baseNameOf defaults;
      enabled = path: !(builtins.elem (baseNameOf path) settings.disabledConfig);
      selected = lib.filter enabled defaults;
      reserved = [ entry ] ++ names ++ map baseNameOf (builtins.attrNames files);
      extra = file: !(builtins.elem file reserved);

      target = file: lib.nameValuePair ".config/${name}/${file}";
      sources = lib.listToAttrs (map (path: lib.nameValuePair (baseNameOf path) path) selected);
      configFiles = sources // {
        ${entry} = render (map baseNameOf selected ++ settings.extraConfig);
      };
    in
    {
      options = {
        disabledConfig = mkOption {
          type = types.listOf (types.enum names);
          default = [ ];
        };
        extraConfig = mkOption {
          type = types.listOf (types.addCheck filename extra);
          default = [ ];
        };
      };

      package = lib.mkDefault (group name (files // lib.mapAttrs' target configFiles));
    };
}
