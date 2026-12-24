{
  config,
  lib,
  pkgs,
  options,
  ...
}:
let
  inherit (lib) mkOption types;
  unit = options.systemd.system.units.type.nestedTypes.elemType;
  directory = "systemd/system/";
  target = types.strMatching "[a-zA-Z0-9_@-][a-zA-Z0-9_.@-]*(/[a-zA-Z0-9_@-][a-zA-Z0-9_.@-]*)*";
  key = path: builtins.hashString "sha256" path;
  files = config.systemFiles;
  root = path: "/nix/var/nix/gcroots/workbench-$UID-${key path}";
  check = builtins.readFile ./check-file.sh;

  checkFile =
    path: file:
    let
      created = lib.optionalString (file.creates != [ ]) " ${lib.escapeShellArgs file.creates}";
    in
    ''check_system_file "/etc/${path}" "${root path}"${created}'';

  # Activation changes must clean up the old enablement before applying the new policy.
  hookName =
    path:
    let
      name = lib.replaceStrings [ "." "@" ] [ "-" "-" ] (baseNameOf path);
      activation = files.${path}.activation or null;
      kind = if activation == null then "file" else activation;
    in
    "${kind}-${name}-${builtins.substring 0 12 (key path)}";

  errors =
    path: file:
    let
      name = lib.removePrefix directory path;
      isUnit = lib.hasPrefix directory path && unit.check name;
    in
    lib.optional (!target.check path) "Invalid /etc path: ${path}"
    ++ lib.optional (
      isUnit != (file.activation != null)
    ) "System units require activation and ordinary files must omit it: ${path}"
    ++ lib.optional (
      isUnit && builtins.elem name config.systemd.system.units
    ) "Conflicting system unit: ${name}"
    ++ lib.optional (lib.any (other: lib.hasPrefix "${path}/" other) (
      builtins.attrNames files
    )) "A system file cannot also be a directory: ${path}"
    ++ map (other: "Missing system file ${other} required by ${path}.") (
      lib.subtractLists (builtins.attrNames files) file.after
    );

  # Each file has its own lifecycle so removing one runs its previous cleanup.
  resource =
    path: file:
    let
      source = pkgs.runCommand "workbench-${baseNameOf path}" { } ''
        cp --dereference ${lib.escapeShellArg file.source} "$out"
      '';
    in
    lib.nameValuePair (hookName path) {
      after = map hookName file.after;
      runtimeInputs = [ pkgs.diffutils ];
      script = ''
        ${lib.toShellVars {
          target = "/etc/${path}";
          inherit source;
          inherit (file) mode;
          activation = if file.activation == null then "" else file.activation;
        }}
        root="${root path}"
        ${check}
        on_remove() {
            :
            ${lib.optionalString (file.creates != [ ]) ''
              sudo rm --force -- ${lib.escapeShellArgs file.creates} || return 1
            ''}
            ${file.onRemove}
        }
        ${builtins.readFile ./files.sh}
      '';
    };
in
{
  options.systemFiles = mkOption {
    default = { };
    description = "Root-owned regular files relative to /etc.";
    type = types.attrsOf (
      types.submodule {
        options = {
          source = mkOption {
            type = types.either types.path types.package;
            description = "File to install.";
          };
          mode = mkOption {
            type = types.enum [
              "0644"
              "0755"
            ];
            default = "0644";
            description = "File permissions.";
          };
          activation = mkOption {
            type = types.nullOr (
              types.enum [
                "enable"
                "start"
                "manual"
              ]
            );
            default = null;
            description = "How to activate a systemd unit. Required for units only.";
          };
          after = mkOption {
            type = types.listOf target;
            default = [ ];
            description = "Managed files to install before this one.";
          };
          creates = mkOption {
            type = types.listOf (types.strMatching "(/[a-zA-Z0-9_.@-]+)+");
            default = [ ];
            description = "Files or links that systemd creates from this file. Removed with it.";
          };
          onRemove = mkOption {
            type = types.lines;
            default = "";
            description = "Repeatable clean-up that runs before the file is removed.";
          };
        };
      }
    );
  };

  config = {
    checks = lib.mapAttrsToList checkFile files;
    systemScript = lib.mkIf (files != { }) check;
    errors = lib.concatLists (lib.mapAttrsToList errors files);
    hooks = lib.mapAttrs' resource files;
  };
}
