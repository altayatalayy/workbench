# Configure Workbench

In `flake.nix`, pass any combination of [profiles](profiles/default.nix), individual modules and
local files to `workbench.lib.mkWorkbench`. Keep new Nix files tracked in Git.

```nix
modules = [
  workbench.profiles.minimal
  workbench.profiles.developer
  workbench.modules.fonts
  ./user.nix
];
```

## Personal settings

In `user.nix`, set individual programs, project directories and configuration files.

```nix
{ pkgs, ... }:
{
  packages = [ pkgs.hello ];
  programs.copilot.enable = false;

  programs.zsh.disabledConfig = [ "prompt.zsh" ];
  programs.zsh.extraConfig = [ "personal.zsh" ];
  programs.git.extraConfig = [ "user.config" ];

  directories = [ "documents" ];
  programs.direnv.trustedDirectories = [ "projects/work" ];
}
```

- The developer profile enables Claude Code, Codex and Copilot. All starter
  templates disable Claude Code in `user.nix`. Workbench downloads and runs the vendor's
  current installer when an agent is missing. Agents manage their own releases.
- Workbench installs missing Neovim plugins and parsers. To update them, run
  `:lua vim.pack.update()`, restart Neovim and run `:TSUpdate`.
- For `shell`, `zsh`, `tmux`, `alacritty` and `git`, Workbench generates the entry file.
  It omits disabled defaults and loads extras in list order. Put extra files under
  `overrides/.config/<program>/`, for example `overrides/.config/zsh/personal.zsh`.
- Replace any file by mirroring its path under `overrides/`. Set `dotfiles.tmux = null;`
  to skip the whole tmux group.
- Nix provides the tmux plugins. To change them, list every package that you want:
  `programs.tmux.plugins = with pkgs.tmuxPlugins; [ sensible yank resurrect ];`.
- Directory paths are relative to home. Profile activation and direnv trust also create their
  directories. Uninstall keeps them.

For per-directory Git settings, add native includes to `overrides/.config/git/user.config`
and place `work.config` beside it. GitHub CLI selects credentials independently through
`programs.github.profiles`, described under [Authentication](#authentication).

```gitconfig
[includeIf "gitdir:~/projects/work/"]
    path = work.config
```

**Trust is off by default.** Adding a trusted directory lets any current or future `.envrc` in
that directory or its subdirectories run without approval, including changes from collaborators.

## Terminal tools

Zsh uses vi mode. Tab completes commands and paths. Use Ctrl-T to insert a file, Alt-C
to change directories and Ctrl-R to search history. With utilities enabled, Ctrl-T uses
fd and previews files with bat. Use `ll` and `la` for detailed eza listings.

Git uses delta for interactive diffs, remembers conflict resolutions and enables
autosquash and autostash for rebases. Use `git --no-pager diff` for plain output.
A new branch only tracks a remote branch of the same name. The first `git push` creates it.

## Git repositories

List repositories by folder to clone them as bare repositories. Create a worktree for each task.

```nix
programs.repositories = {
  enable = true;
  bare."projects/work/repos" = [ "https://github.com/example/tool.git" ];
};
```

```bash
repo=~/projects/work/repos/tool.git
git --git-dir="$repo" fetch
git --git-dir="$repo" worktree add -b my-feature ~/projects/work/my-feature origin/main
```

- Apply clones missing repositories and sets the URL of `origin`. It adds the `origin/` branches
  that `git clone --bare` leaves out. It does not touch local branches or worktrees.
- A repository that leaves the list stays on disk.
- For private repositories, set up [authentication](#authentication) first.

## Language tools

Neovim enables `language-tools`, which puts language servers, formatters, linters and debug
adapters on PATH for every editor. The [package](packages/language-tools/package.nix) lists the
commands. To use them without Neovim, set `programs.language-tools.enable = true;`.

- Tools from a project's development shell win. Add others through `packages`.
- Outside Workbench, run `nix profile add .#language-tools` from the Workbench checkout.

## Coding agents

Agents use the pinned [engineering standards](https://github.com/altayatalayy/engineering-standards)
by default. Workbench installs the guides under `share/engineering-standards` in its Nix profile
and rewrites links in the shared `AGENTS.md` to absolute store paths.

| Agent | Instructions |
| --- | --- |
| Codex | `~/.codex/AGENTS.md` |
| Claude Code | `~/.claude/CLAUDE.md` |
| GitHub Copilot CLI | `~/.copilot/copilot-instructions.md` |

Use Nix paths relative to `user.nix` for agent instructions. Workbench appends the files in order.
Disable `AGENTS.md` to replace the defaults or leave the agent's file unmanaged.

```nix
{
  programs.codex.extraConfig = [ ./instructions/personal.md ];
  programs.claude.disabledConfig = [ "AGENTS.md" ];
  programs.claude.extraConfig = [ ./instructions/team.md ];
}
```

Set `programs.engineering-standards.enable = false;` to skip shared standards for all agents.
Personal instructions still apply. Keep secrets out of these files because they appear
in the world-readable Nix store.

## Authentication

Profiles give a program plain `environment` values and `secrets`. Each secret names one provider.
See the [full example](templates/full/user.nix).

- `keyring` stores a named value in the desktop Secret Service keyring.
- `bws` reads a Bitwarden Secrets Manager UUID with the token of a BWS profile. Store each
  token in the keyring. Provisioning checks the UUIDs needed by the requesting profiles.
  Internal reads ignore an ambient `BWS_ACCESS_TOKEN`.

```nix
{ config, ... }:
{
  programs.bws.profiles.work.secrets.BWS_ACCESS_TOKEN.keyring.name = "bws-work";

  programs.github.profiles = {
    default.secrets.GH_TOKEN.keyring.name = "github-personal";
    work = {
      activation.directories = [ "projects/work" ];
      secrets.GH_TOKEN.bws = {
        profile = config.programs.bws.profiles.work.ref;
        id = "11111111-1111-1111-1111-111111111111";
      };
    };
  };
}
```

Unlock the keyring before you apply. Enter missing values at the hidden prompts.
Uninstall leaves credentials intact. To replace an entry, run this command with its name.

```bash
nix run .#secret -- provision keyring/bws-work
```

GitHub CLI and BWS CLI use one profile per command. A failed lookup stops the command.

1. Help, version and native login, such as `gh auth login`, run unchanged.
   `gh auth git-credential` still uses a profile.
2. `WORKBENCH_GITHUB_PROFILE` or `WORKBENCH_BWS_PROFILE` selects a profile by name.
3. A nonempty credential, such as `GH_TOKEN` or `BWS_ACCESS_TOKEN`, runs the command unchanged.
4. Otherwise the profile with the deepest activation directory containing the current directory
   applies, then `default`. Without either, the command runs unchanged.

- For GitHub Enterprise, set `environment.GH_HOST` and `secrets.GH_ENTERPRISE_TOKEN`.
- The full template disables NetBird. To use it, set `programs.netbird.enable = true;`
  and `programs.netbird.profiles.default.secrets.NETBIRD_SETUP_KEY`, or run
  `sudo netbird up` after installation.
- Without profiles, Workbench skips provisioning and installs the original tools.

## Passwordless sudo

All profiles leave this disabled. To allow **every process running as your user** to execute
any command as root without a password, explicitly opt in from the active checkout's `user.nix`.

```nix
programs.passwordless-sudo.enable = true;
```

This includes plugins, coding agents and scripts. A shared module can enable it on every
machine that imports it. Workbench does not require this option.

Run `nix run .#apply` with existing sudo access. Workbench manages only
`/etc/sudoers.d/99-workbench` for the invoking account. It refuses conflicting files.
Verify with `sudo -k -n /usr/bin/id -u` (expected output `0`).
To revoke the rule, set the option to false and apply again, or uninstall Workbench.
Other sudo policies remain in effect.

## Host settings

Bootstrap sets `platform` in `user.nix` to match the host (for example, `"ubuntu-22.04"`).
The default is `"ubuntu-26.04"`.
After a distribution upgrade, change this setting and rerun `nix run .#apply`.
Bootstrap also lets Nix run several builds at once, one for every four processor cores. To change
that, edit `max-jobs` in `~/.config/nix/nix.conf`.
Nix selects the CPU architecture and rejects incompatible modules. Apply verifies the host.

Before it changes anything, apply checks that every file it installs is missing or already
managed by Workbench. It does not look for other installations of the same tools, so remove
those first. For example, use one source for Docker and one for Recall.

Apply repairs missing packages, group membership and inactive services.
Uninstall leaves system packages, repositories and groups in place.

- [Security updates](packages/security-updates/module.nix) manages the APT policy by default.
- Alacritty enables the [graphics module](packages/graphics/module.nix), which links Nix's Mesa
  drivers at `/run/opengl-driver`. Programs from Nix can then use Intel and AMD GPUs, but not the
  proprietary NVIDIA driver.
- The Docker group grants root-equivalent access. Review the [Docker module](packages/docker).
- The tmux server starts through the `tmux.socket` user unit and gets your login environment.
  Before the first apply, end any tmux server started outside systemd. Its sessions become
  unreachable otherwise. If an upgraded tmux cannot attach to a running server, restart
  `tmux.service`. This ends its sessions. Run Workbench outside tmux when you remove the tmux
  module or uninstall.
- Recall requires a systemd user session. To keep a standalone installation, set
  `programs.recall.enable = false;`. Otherwise remove it with its own uninstaller first.
  Workbench uses sudo to grant `CAP_SYS_PTRACE` to a private hotkey copy when needed. Sign out
  and back in for GNOME to discover the extension.

## Compose configurations

Run Workbench from one checkout per machine. Export personal settings as a module alongside
the standalone flake outputs. Include the personal override directory only in the exported
module. The active checkout already supplies its own editable `overrides/`.

```nix
workbench.lib.mkWorkbench { inherit modules; } // {
  workbenchModule = {
    imports = modules;
    overrides = [ ./overrides ];
  };
}
```

In the work flake, set `inputs.workbench.follows = "personal/workbench";` to share one version.
Pass dependencies under their own module argument to keep Workbench inputs separate.

```nix
workbench.lib.mkWorkbench {
  dependencies = { inherit tools; };
  modules = [
    personal.workbenchModule
    (workbench.lib.discoverPackages ./packages)
    ./user.nix
  ];
}
```

Discovery imports each `module.nix` and declares `programs.<parent-directory>.enable`.
Use unique directory names and wrap package settings in `lib.mkIf config.programs.<name>.enable`.
Use `lib.mkDefault` for settings that another module may replace.

Imported override directories enter the Nix store. Later directories win per file, followed
by the active checkout. Commit personal changes and refresh the personal input to pick them up.
Keep secrets out of imported files.

## Custom modules

Add `imports = [ ./modules/client ];` to `user.nix`. In `modules/client/default.nix`, declare
only what the application needs. This example uses the BWS module.

```nix
{ config, pkgs, ... }:
{
  packages = [ pkgs.httpie ];
  dotfiles.client = ./dotfiles;

  hooks.client = {
    script = ./client.sh;
    runtimeInputs = [ pkgs.curl ];
    environment.CLIENT_URL = "https://client.example";
    secrets.CLIENT_TOKEN.bws = {
      profile = config.programs.bws.profiles.work.ref;
      id = "33333333-3333-3333-3333-333333333333";
    };
  };
}
```

Module dotfiles mirror `$HOME`, so keep credentials out of them. Nix merges the groups of all
modules and rejects two modules that claim the same file. For a file that needs an absolute home
path, use a [hook](packages/direnv/hook.sh).
To select profiles for a command, declare `programs.<name>.profiles` with
`secretOptions.profiles` and add a `wrappers.<name>` entry, as
[GitHub CLI](packages/github/module.nix) does.

To register a provider, follow [keyring](packages/keyring/module.nix). Its `secretProviders`
entry gives the reference type and `resolve`, which returns a `name`, an absolute `get` command,
an optional `store` command and any `requires` checks. `get` exits 3 only for a missing entry.

### Hooks

Workbench manages packages, dotfiles, `/etc` files and services from their declarations. For
anything else, a module provides a script with an `install()` function. `clean()` and
`check_clean()` are optional.

- `install()` runs on every apply, after packages, links and user services are ready. Return
  early when nothing is missing, and recover when an earlier run stopped halfway.
- `clean()` runs once when the module leaves the configuration or you uninstall Workbench.
  It comes from the previous generation. Remove only what `install()` added.
- `check_clean()` runs before apply or uninstall changes anything. Fail when `clean()` could not
  finish, and change nothing.
- Scripts run in dependency order. Set `after = [ "name" ];` to run after another module's
  script. Cleanup runs in reverse.
- Workbench does not undo changes that a script made before it failed. When a new version of a
  module replaces older files, its `install()` removes them.

Call `load_secrets` in `install()` after any early returns. It provisions missing entries and
exports the script's secrets. Wrapper credentials are provisioned after the conflict check and
before Workbench installs anything.
Use `environment` for nonsecret strings, `WORKBENCH` for the profile path,
`WORKBENCH_RECORDS` for ownership records and `fail 'message'` to stop on errors.

### System dependencies

Declare host packages and services inside the enabled module. Restrict releases with
`supportedPlatforms` and architectures with `supportedSystems` when needed.

```nix
{ platforms, ... }:
{
  supportedPlatforms.client = platforms.ubuntu;
  ubuntu.apt.packages = [ "openssh-server" ];
  systemd.system.units = [ "ssh.socket" ];
}
```

Settings under `ubuntu` only apply there. When Ubuntu releases need different packages, check
the version.

```nix
{ lib, platform, ... }:
{
  ubuntu.apt.packages = lib.optional (lib.versionOlder platform.version "24.04") "client-legacy";
}
```

[Docker](packages/docker/module.nix) shows how to declare a signed APT repository.
Workbench fetches the key using its URL and hash. Source files can use `@codename@` and
`@architecture@` for the release and Debian architecture. After a release upgrade, apply
replaces the previous source unless you edited it.

Declare snaps with `ubuntu.snap.packages = [ "chromium" ];`. Workbench installs snapd and missing
snaps. Snapd handles refreshes. Uninstall leaves snaps installed.

For user services, add packages containing `lib/systemd/user/` to `systemd.user.packages`.
Map unit names to their target in `systemd.user.units`. Use `null` for units started on demand.
[Recall](packages/recall/module.nix) shows both forms. Apply starts units that have a target,
sockets first, and stops units that leave the configuration. It never restarts a running unit.
A changed unit switches after a reboot. For anything but a socket, apply also prints the
command that restarts it now.

### Managed system files

Use `systemFiles` for root-owned files under `/etc`. Paths are relative to that directory.

```nix
systemFiles."systemd/system/example.service" = {
  source = "${package}/lib/systemd/system/example.service";
  activation = "enable";
};

systemFiles."NetworkManager/dispatcher.d/90-example" = {
  source = "${package}/lib/NetworkManager/dispatcher.d/90-example";
  mode = "0755";
  after = [ "systemd/system/example.service" ];
};
```

- Files default to `0644`. Workbench rejects symlinks, existing unmanaged files and local edits.
  Nix GC roots retain the installed contents and their store references.
- For systemd units, choose `enable` to enable and start, `start` to run at each activation,
  or `manual` to load the unit without starting it.
- Files under `tmpfiles.d` take effect during apply and at every boot. List the paths that they
  create in `creates`. Apply checks that those are free and uninstall removes them.
- Removal reverses `after` ordering. Use `onRemove` for repeatable cleanup after stopping
  a unit and before removing its file. It runs as the desktop user and may invoke sudo.

## Healthchecks

Apply and `nix run .#healthcheck` check that the enabled packages work. A failed healthcheck
keeps the installation and does not stop the others. Workbench checks every declared service on
its own. For anything else, declare a script next to the package's other settings.

```nix
{ lib, ... }:
{
  healthchecks.notes.script = "notes --version";
  healthchecks.recall = lib.mkForce null;
}
```

- A script fails when any of its commands fails. Use `fail 'message'` to explain the problem and
  `runtimeInputs` to add tools.
- It runs again and again on real machines, so it must not change anything.
- It must pass right after the first apply, before the next login. Leave out remote logins and
  anything that needs a new desktop session.
- Definitions of the same script add up. Use `lib.mkForce` to replace one, or `null` to omit it.

## Backups

Workbench backs up application data every day at noon with [restic](https://restic.net) into
`~/workbench-backups`. It keeps every copy from the last 7 days, then 4 weekly and 12 monthly
copies. The first apply asks for a password and stores it in your keyring as `keyring/backup`.
Another computer needs the same password to read the backup.

| Command | Effect |
| --- | --- |
| `nix run .#backup` | Back up now |
| `nix run .#backup -- /media/usb/workbench-backups` | Back up, then write a checked copy there |
| `nix run .#restore` | List the newest copy of each package |
| `nix run .#restore -- zsh` | Choose a copy of one package |
| `nix run .#restore -- all` | Restore the newest copy of every package |

To restore from another folder, put its path first, for example
`nix run .#restore -- /media/usb/workbench-backups all`. A path must contain a slash.

A backup folder on the same disk does not survive a disk failure, so copy it to another disk.
Use the command above, because a copy made by hand during a backup can be incomplete.
Restore overwrites files but keeps newer ones that the copy lacks. It first saves the current data
to your backup folder, where the list marks it `before restore`.

By default Workbench saves the Recall database, Zsh history and Neovim undo and shada files. Shells
write their history at their own pace, so the latest commands can be missing. Close an editor or
shell before you restore its files. A failed backup sends a desktop notification.

```nix
{ lib, ... }:
{
  programs.backup.directory = "/mnt/data/backups";
  backups.notes.paths = [ "notes" ];
  backups.zsh.paths = [ ".zsh_history" ];
  backups.neovim = lib.mkForce null;
}
```

- The backup folder can be relative to home or absolute. Create an absolute folder yourself, so
  that Workbench notices when its disk is not mounted. Changing the setting does not move
  existing copies.
- `paths` lists files and directories relative to home. Missing ones are skipped. Paths for the
  same package add up.
- Disabling a package also disables its backup. Existing copies stay in the folder.
- For data that a program can change during a backup, set `scripts.save` and `scripts.restore`
  instead. `save` writes files to its empty current directory. `restore` finds the same files in
  its current directory. Add tools with `scripts.runtimeInputs`. See the
  [Recall module](packages/recall/module.nix).
- Keep credentials out of backups. Apply asks for them on a new computer.
- To use another secret provider, set
  `programs.backup.profiles.default.secrets.RESTIC_PASSWORD`. To turn backups off, set
  `programs.backup.enable = false;`.

## Testing your configuration

Run these from the root of your configuration flake on x86-64 Linux with KVM access.

- `nix run .#test` applies your configuration twice, reboots, runs the healthchecks and
  uninstalls. This can download several gigabytes.
- `nix run .#vm` opens a guest shell with `check`, `apply`, `healthcheck` and `uninstall`
  commands. Exit to discard the VM. Press Ctrl-A, then X to stop a guest that hangs.

To test something else, add a [healthcheck](#healthchecks). To save time, leave out programs that
take long to download. This setting only affects the VM.

```nix
testing.disabledPrograms = [ "chromium" "codex" ];
```

Each run uses a fresh Ubuntu user, the built configuration and a copy of `overrides/`. The VM has
its own keyring with a dummy value for each `keyring` secret, so logins fail there. It does not
connect NetBird or clone repositories. There is no graphical session. The VM can read the host
Nix store. Only run trusted configurations. Keep secrets out of the store, overrides and serial
logs.

## Developing Workbench

| Directory | Content |
| --- | --- |
| `packages/` | Programs that a configuration turns on or off |
| `modules/` | Infrastructure such as dotfiles, hooks, system files and secrets |
| `lib/` | Evaluation, supported platforms and helpers that modules get as `utils` |
| `vm/` | Disposable test VMs |

A module adds its own part of an installation through the internal `lifecycle` options.
The [healthchecks module](modules/healthchecks/default.nix) is a small example.

Run `nix fmt` to format and lint the sources, and `nix flake check` for all local checks. In the
Workbench checkout, `test` runs framework integration tests instead of a single configuration.

| Command | Coverage |
| --- | --- |
| `nix run .#test` | Standard suite on all releases |
| `nix run .#test -- 24.04` | Standard suite on one release |
| `nix run .#test -- --full` | Full suite on the newest release |
| `nix run .#test -- --full 22.04` | Full suite on one release |
| `nix run .#test -- --full --all` | Full suite on all releases |

Both suites test bootstrap, conflicts, credential ordering, activation, healthchecks, retries,
reboot, profile changes, backups and uninstall. They use real sudo, systemd and a GNOME keyring
on a fresh disk for each release. The standard suite uses GitHub CLI, Git, tmux, Zsh
and Ubuntu's unattended upgrades with external guest networking blocked.

The full suite adds all profiles, including Docker, NetBird and Neovim plugins. It leaves out
Chromium and the coding agents, which take long to download. It checks that Recall saves a tmux
session and matches the release's GNOME version. Recall's repository tests its desktop behavior.

The runner requires x86-64 Linux, read and write access to `/dev/kvm` and Nix under
`/nix/store`. It shares the host store read-only with a guest-local writable layer.
The first run needs internet access for missing Nix dependencies and pinned Ubuntu images.
Nix keeps the images in its store until you collect garbage.
Releases run at the same time, each with 4 GB of memory.
Serial logs live under `$XDG_CACHE_HOME/workbench-vm`
(default `~/.cache/workbench-vm`).
