{
  config,
  lib,
  pkgs,
  secretOptions,
  utils,
  ...
}:
let
  inherit (lib) mkOption types;
  inherit (config.programs.backup) directory;
  inherit (utils) homePath;
  jobs = config.backups;
  names = builtins.attrNames jobs;

  pathsOf = job: job.paths or [ ];

  script =
    description:
    mkOption {
      type = utils.bashCode;
      inherit description;
    };

  # Map each package with scripts to the executable of this kind.
  scripts =
    kind:
    lib.mapAttrs (
      name: job:
      lib.getExe (
        utils.program {
          name = "${kind}-${name}";
          inherit (job.scripts) runtimeInputs;
          text = job.scripts.${kind};
          strict = true;
        }
      )
    ) (lib.filterAttrs (_: job: job ? scripts) jobs);

  tool = secretOptions.command {
    name = "workbench-backup";
    runtimeInputs = with pkgs; [
      coreutils
      diffutils
      findutils
      gnugrep
      jq
      restic
      util-linux
    ];
    text = ''
      ${lib.toShellVars {
        inherit directory names;
        paths = lib.mapAttrs (_: job: lib.concatStringsSep "\n" (pathsOf job)) jobs;
        save_scripts = scripts "save";
        restore_scripts = scripts "restore";
      }}
      ${builtins.readFile ./repository.sh}
      ${builtins.readFile ./backup.sh}
      ${builtins.readFile ./restore.sh}

      case ''${1:-} in
          backup) run_backup "''${@:2}" ;;
          restore) run_restore "''${@:2}" ;;
          *) fail 'Usage: workbench-backup backup|restore' ;;
      esac
    '';
  };
  command = lib.getExe config.wrappers.backup.program;

  # The commands give "all" and "before-restore" their own meaning.
  reserved = [
    "all"
    "before-restore"
  ];

  jobErrors =
    name: job:
    let
      contains = path: lib.hasPrefix "${path}/" "${directory}/";
    in
    lib.optional (builtins.elem name reserved) "The backup name ${name} is reserved."
    ++ lib.optional (lib.any contains (pathsOf job)) "backups.${name} contains the backup folder.";
in
{
  options = {
    backups = utils.omittable "Data to back up by package. Null omits a package." (
      types.attrTag {
        paths = mkOption {
          type = types.listOf homePath;
          description = "Home-relative files and directories.";
        };
        scripts = mkOption {
          type = types.submodule {
            options = {
              save = script "Writes the data to the empty current directory.";
              restore = script "Loads the data that save wrote from the current directory.";
              inherit (utils.scriptOptions) runtimeInputs;
            };
          };
          description = "Scripts for data that a program can change during a backup.";
        };
      }
    );

    programs.backup = {
      profiles = secretOptions.defaultProfile;
      directory = mkOption {
        type = types.either homePath (types.strMatching "(/[a-zA-Z0-9_. +@-]+)+");
        default = ".local/share/workbench/backups";
        description = "Backup folder, relative to home or absolute.";
      };
    };
  };

  config = lib.mkIf (config.programs.backup.enable && jobs != { }) {
    errors =
      utils.validateNames "backup names" utils.identifier jobs
      ++ lib.concatLists (lib.mapAttrsToList jobErrors jobs);

    programs.backup.profiles.default.secrets.RESTIC_PASSWORD = lib.mkDefault {
      keyring.name = "backup";
    };
    wrappers.backup = {
      package = tool;
      required = true;
    };

    commands = lib.genAttrs [ "backup" "restore" ] (
      action: pkgs.writeShellScriptBin action ''exec ${command} ${action} "$@"''
    );

    systemd.user = {
      packages = [
        (utils.userUnits ./systemd {
          backup = command;
          notify = lib.getExe' pkgs.libnotify "notify-send";
        })
      ];
      units = {
        "workbench-backup.timer" = "timers.target";
        "workbench-backup.service" = null;
        "workbench-backup-failed.service" = null;
      };
    };
  };
}
