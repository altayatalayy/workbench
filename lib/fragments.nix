{ lib, pkgs }:
let
  inherit (lib) mkOption types;

  filename = types.strMatching "[a-zA-Z0-9_][-a-zA-Z0-9_.]*";
in
{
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
      sources = lib.genAttrs' selected (path: lib.nameValuePair (baseNameOf path) path);
      configFiles = sources // {
        ${entry} = render (map baseNameOf selected ++ settings.extraConfig);
      };
    in
    {
      options = {
        disabledConfig = mkOption {
          type = types.listOf (types.enum names);
          default = [ ];
          description = "Default files to leave out.";
        };
        extraConfig = mkOption {
          type = types.listOf (types.addCheck filename extra);
          default = [ ];
          description = "Files to load after the defaults, from overrides/.config/${name}.";
        };
      };

      package = lib.mkDefault (
        pkgs.linkFarm "workbench-${name}-dotfiles" (files // lib.mapAttrs' target configFiles)
      );
    };
}
