# Backups

Workbench backs up application data every day at noon with [restic](https://restic.net) into
`~/.local/share/workbench/backups`. It keeps every copy from the last 7 days, then 4 weekly and 12
monthly copies. A failed backup sends a desktop notification.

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

## Git repositories

Every [repository in your configuration](configuration.md#git-repositories) has its own backup, for
example `repository-tool`. It contains what only exists on your computer:

- commits that you have not pushed, on any branch, and stashes
- new and changed files in every worktree below your home directory
- Git LFS files that these commits and files need

It leaves out files that Git ignores. Restored files are no longer staged.

On a new computer, run `nix run .#apply` first, so that Workbench clones the repositories. Then
restore the backup to recreate the worktrees in the same directories. This needs access to the
remote repository, because the backup does not contain pushed commits.

Restore never replaces existing worktrees, branches or stashes. It puts the saved version under
`refs/restored/` in the repository instead and prints the exact name.

```bash
repo=~/projects/work/repos/tool.git
git --git-dir="$repo" for-each-ref refs/restored
git --git-dir="$repo" log refs/restored/heads/my-feature
```

## Change the password

The backup folder and your keyring both store the password. Change it in both, otherwise the next
backup fails. The first command asks for the old password and then for the new one.

```bash
nix run nixpkgs#restic -- --repo ~/.local/share/workbench/backups key passwd
nix run .#secret -- provision keyring/backup
```

Existing copies stay readable with the new password. A copy on another disk keeps the old password
until you copy the backup there again.

## Settings

By default Workbench saves the Recall database, Zsh history, Neovim undo and shada files and local
work in your repositories. A package that you disable is no longer backed up. Its existing copies
stay.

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
