{
  config,
  lib,
  secretOptions,
  utils,
  ...
}:
let
  inherit (lib) mkOption types;
  inherit (config) hooks;

  names = builtins.attrNames hooks;
  missing = lib.subtractLists names (lib.concatMap (name: hooks.${name}.after) names);
  self = lib.filter (name: builtins.elem name hooks.${name}.after) names;
  sorted = lib.toposort (a: b: builtins.elem a hooks.${b}.after) names;
  order = sorted.result or [ ];

  hook = types.submodule {
    options =
      utils.scriptOptions
      // secretOptions.fields
      // {
        after = mkOption {
          type = types.listOf utils.identifier;
          default = [ ];
          description = "Hooks that run before this one.";
        };
      };
  };

  executable =
    name: settings:
    lib.getExe (
      utils.program {
        name = "workbench-${name}-hook";
        inherit (settings) runtimeInputs;
        text = ''
          action=$1
          ${secretOptions.forHook settings}
          ${settings.script}

          case $action in
              install) declare -F install >/dev/null || fail 'Define install() for ${name}.' ;;
              check_clean | clean) declare -F "$action" >/dev/null || exit 0 ;;
              *) fail 'Expected install, check_clean or clean.' ;;
          esac

          "$action"
        '';
      }
    );
in
{
  options.hooks = mkOption {
    type = types.attrsOf hook;
    default = { };
    description = "Scripts that install and clean up what no other setting covers.";
  };

  config = {
    errors =
      utils.validateNames "hook names" utils.identifier hooks
      ++ map (name: "Hook ${name} depends on itself.") self
      ++ lib.optional (missing != [ ]) "Missing hooks: ${lib.concatStringsSep ", " missing}"
      ++ lib.optional (
        sorted ? cycle
      ) "Workbench hook cycle: ${lib.concatStringsSep " -> " sorted.cycle}";

    lifecycle = {
      script = lib.toShellVar "hook_names" order;
      files.hooks = lib.getExe (
        utils.program {
          name = "workbench-hooks";
          text = ''
            ${lib.toShellVars {
              inherit order;
              reverse_order = lib.reverseList order;
              scripts = lib.mapAttrs executable hooks;
            }}
            ${builtins.readFile ./hooks.sh}
            run_hooks "$@"
          '';
        }
      );
    };
  };
}
