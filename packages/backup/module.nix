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

  script =
    description:
    mkOption {
      type = types.nullOr (types.coercedTo types.path builtins.readFile types.lines);
      default = null;
      inherit description;
    };

  # Map each package with this kind of script to its executable.
  scripts =
    kind:
    lib.mapAttrs (
      name: job:
      lib.getExe (
        utils.program {
          name = "${kind}-${name}";
          inherit (job) runtimeInputs;
          text = job.${kind};
          strict = true;
        }
      )
    ) (lib.filterAttrs (_: job: job.${kind} != null) jobs);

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
        paths = lib.mapAttrs (_: job: lib.concatStringsSep "\n" job.paths) jobs;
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
  command = lib.getExe (secretOptions.wrapper "backup");

  units = pkgs.linkFarm "workbench-backup-units" (
    lib.mapAttrs'
      (name: text: {
        name = "lib/systemd/user/${name}";
        value = pkgs.writeText name text;
      })
      {
        "workbench-backup.timer" = ''
          [Unit]
          Description=Back up application data every day

          [Timer]
          # At noon a laptop is usually on, with its keyring unlocked.
          OnCalendar=12:00
          # Catch up after the computer was off.
          Persistent=true
        '';
        "workbench-backup.service" = ''
          [Unit]
          Description=Back up application data
          StartLimitIntervalSec=1h
          StartLimitBurst=3
          OnFailure=workbench-backup-failed.service

          [Service]
          Type=oneshot
          ExecStart=${command} backup
          # A run that catches up at login can find the keyring still locked.
          Restart=on-failure
          RestartSec=5min
        '';
        "workbench-backup-failed.service" = ''
          [Unit]
          Description=Report a failed backup

          [Service]
          Type=oneshot
          # systemd also starts this unit before each retry.
          ExecCondition=/bin/systemctl --user --quiet is-failed workbench-backup.service
          ExecStart=${lib.getExe' pkgs.libnotify "notify-send"} --urgency=critical "Backup failed" \
              "Run nix run .#backup in your configuration to see the error."
        '';
      }
  );

  # The commands give "all" and "before-restore" their own meaning.
  reserved = [
    "all"
    "before-restore"
  ];

  jobErrors =
    name: job:
    let
      scripted = job.save != null || job.restore != null;
      contains = path: lib.hasPrefix "${path}/" "${directory}/";
    in
    lib.optional (builtins.elem name reserved) "The backup name ${name} is reserved."
    ++ lib.optional (
      (job.paths != [ ]) == scripted || (job.save == null) != (job.restore == null)
    ) "Set either paths or both save and restore in backups.${name}."
    ++ lib.optional (lib.any contains job.paths) "backups.${name} contains the backup folder.";
in
{
  options = {
    backups = utils.omittable "Data to back up by package. Null omits a package." (
      types.submodule {
        options = {
          paths = mkOption {
            type = types.listOf homePath;
            default = [ ];
            description = "Home-relative files and directories.";
          };
          save = script "Writes the data to the empty current directory.";
          restore = script "Loads the data that save wrote from the current directory.";
          inherit (utils.scriptOptions) runtimeInputs;
        };
      }
    );

    programs.backup = {
      profiles = secretOptions.defaultProfile;
      directory = mkOption {
        type = types.either homePath (types.strMatching "(/[a-zA-Z0-9_. +@-]+)+");
        default = "workbench-backups";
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
    wrappers.backup.package = tool;

    commands = lib.genAttrs [ "backup" "restore" ] (
      action: pkgs.writeShellScriptBin action ''exec ${command} ${action} "$@"''
    );

    systemd.user = {
      packages = [ units ];
      units = {
        "workbench-backup.timer" = "timers.target";
        "workbench-backup.service" = null;
        "workbench-backup-failed.service" = null;
      };
    };
  };
}
