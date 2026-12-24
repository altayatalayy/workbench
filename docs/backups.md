# Backups

Workbench backs up application data every day at noon with [restic](https://restic.net) into
`~/workbench-backups`. It keeps every copy from the last 7 days, then 4 weekly and 12 monthly
copies. A failed backup sends a desktop notification.

The first apply asks for a password and stores it in your keyring as `keyring/backup`. **Keep this
password somewhere else too.** Another computer needs it to read the backup.

| Command | Effect |
| --- | --- |
| `nix run .#backup` | Back up now |
| `nix run .#backup -- /media/usb/workbench-backups` | Back up, then write a checked copy there |
| `nix run .#restore` | List the newest copy of each package |
| `nix run .#restore -- zsh` | Choose a copy of one package |
| `nix run .#restore -- all` | Restore the newest copy of every package |

## Copy to another disk

A backup folder on the same disk does not survive a disk failure. Copy it to another disk with
`nix run .#backup -- PATH`. A copy made by hand during a backup can be incomplete.

## Restore

- Close editors and shells before you restore their files.
- Restore first saves the current data to your backup folder. The list marks it `before restore`.
- Restore overwrites files. It keeps files that the copy does not contain.
- To restore from another folder, put its path first, for example
  `nix run .#restore -- /media/usb/workbench-backups all`. The path must contain a slash.

## Settings

By default Workbench saves the Recall database, Zsh history and Neovim undo and shada files. A
package that you disable is no longer backed up. Its existing copies stay.

```nix
{ lib, ... }:
{
  programs.backup.directory = "/mnt/data/backups";
  backups.notes.paths = [ "notes" ];
  backups.zsh.paths = [ ".zsh_history" ];
  backups.neovim = lib.mkForce null;
}
```

- `directory` is absolute or relative to home. Create an absolute folder yourself, so that
  Workbench notices when its disk is not mounted. Existing copies do not move to a new folder.
- `paths` lists files and directories relative to home. Paths for the same package add up.
  Backups skip missing ones.
- Keep credentials out of backups. Apply asks for them on a new computer.
- To store the password with another provider, set
  `programs.backup.profiles.default.secrets.RESTIC_PASSWORD`.
- To turn backups off, set `programs.backup.enable = false;`.

### Data that changes during a backup

A plain copy of a database can be damaged when a program writes to it. Use scripts instead of
`paths`. The [Recall module](../packages/recall/module.nix) is a complete example.

```nix
backups.tasks.scripts = {
  save = "tasks export >tasks.json";
  restore = "tasks import <tasks.json";
  runtimeInputs = [ pkgs.tasks ];
};
```

`save` writes files to its empty current directory. `restore` finds the same files in its current
directory.
