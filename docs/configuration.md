# Configure Workbench

Workbench builds your machine from the modules that you list in `flake.nix`. Combine
[profiles](../profiles/default.nix), single modules and your own files. Track new Nix files in Git,
because Nix ignores the others.

```nix
modules = [
  workbench.profiles.minimal
  workbench.profiles.developer
  workbench.modules.fonts
  ./user.nix
];
```

## Personal settings

Set programs, packages and directories in `user.nix`.

```nix
{ pkgs, ... }:
{
  packages = [ pkgs.hello ];
  programs.copilot.enable = false;
  directories = [ "documents" ];
  programs.direnv.trustedDirectories = [ "projects/work" ];
}
```

- Directory paths are relative to home. Apply creates them and uninstall keeps them.
- **Direnv trusts no directory by default.** In a trusted directory and its subdirectories, every
  current and future `.envrc` runs without approval, including changes from collaborators.

## Dotfiles

To replace a file, mirror its path under `overrides/`. To skip all dotfiles of a program, set its
group to null, for example `dotfiles.tmux = null;`.

`shell`, `zsh`, `tmux`, `alacritty` and `git` split their settings into several files. Leave out
defaults or add your own files without replacing the rest.

```nix
{
  programs.zsh.disabledConfig = [ "prompt.zsh" ];
  programs.zsh.extraConfig = [ "personal.zsh" ];
  programs.git.extraConfig = [ "user.config" ];
}
```

Put extra files under `overrides/.config/<program>/`, for example
`overrides/.config/zsh/personal.zsh`. They load after the defaults, in list order.

For Git settings that depend on the directory, add native includes to
`overrides/.config/git/user.config` and place `work.config` beside it.

```gitconfig
[includeIf "gitdir:~/projects/work/"]
    path = work.config
```

## Git repositories

List repositories by folder. Apply clones the missing ones as bare repositories, so that each
task can have its own worktree.

```nix
programs.repositories = {
  enable = true;
  bare."projects/work/repos" = [ "https://github.com/example/tool.git" ];
};
```

```bash
repo=~/projects/work/repos/tool.git
git --git-dir="$repo" worktree add -b my-feature ~/projects/work/my-feature origin/main
```

- For private repositories, set up [authentication](authentication.md) first.
- Apply sets the URL of `origin` and adds the `origin/` branches that `git clone --bare` leaves
  out. It does not touch local branches or worktrees.
- A timer fetches every hour, so that `origin/` stays current. It never changes local branches or
  files. Set `fetch` to another [calendar event][calendar], for example `"daily"`, or to `null` to
  turn it off. To see failures, run `journalctl --user --unit workbench-fetch`.
- A repository that leaves the list stays on disk.
- [Backups](backups.md#git-repositories) save the work that you have not pushed.

[calendar]: https://www.freedesktop.org/software/systemd/man/latest/systemd.time.html

## Terminal tools

- Zsh uses vi mode. Tab completes commands and paths. Press Ctrl-T to insert a file, Alt-C to
  change directories and Ctrl-R to search history. `ll` and `la` list files in detail.
- Git uses delta for interactive diffs. Run `git --no-pager diff` for plain output. Git remembers
  conflict resolutions and enables autosquash and autostash for rebases.
- A new Git branch only tracks a remote branch of the same name. The first `git push` creates it.
- `git push --force-with-lease` stops when the remote branch has commits that you never had
  locally, even if a background fetch already updated `origin/`.
- The tmux plugins come from Nix. To change them, list every package that you want:
  `programs.tmux.plugins = with pkgs.tmuxPlugins; [ sensible yank resurrect ];`.
- Apply installs missing Neovim plugins and parsers. To update them, run
  `:lua vim.pack.update()`, restart Neovim and run `:TSUpdate`.

## Language tools

Neovim enables `language-tools`, which puts language servers, formatters, linters and debug
adapters on PATH for every editor. The [package](../packages/language-tools/package.nix) lists the
commands. To use them without Neovim, set `programs.language-tools.enable = true;`.

- Tools from a project's development shell win. Add others through `packages`.
- Outside Workbench, run `nix profile add .#language-tools` from the Workbench checkout.

## Coding agents

The developer profile enables Claude Code, Codex and Copilot. The starter templates disable Claude
Code in `user.nix`. When an agent is missing, apply downloads and runs the vendor's current
installer. Agents then update themselves.

| Agent | Instructions |
| --- | --- |
| Codex | `~/.codex/AGENTS.md` |
| Claude Code | `~/.claude/CLAUDE.md` |
| GitHub Copilot CLI | `~/.copilot/copilot-instructions.md` |

Agents follow the shared
[engineering standards](https://github.com/altayatalayy/engineering-standards) by default. Append
your own files in order, or disable `AGENTS.md` to replace the standards for one agent.

```nix
{
  programs.codex.extraConfig = [ ./instructions/personal.md ];
  programs.claude.disabledConfig = [ "AGENTS.md" ];
  programs.claude.extraConfig = [ ./instructions/team.md ];
}
```

- To leave an agent's file unmanaged, disable `AGENTS.md` and add no files.
- To turn the standards off for all agents, set `programs.engineering-standards.enable = false;`.
- Keep secrets out of these files, because every user can read the Nix store.

## Host system

Bootstrap sets `platform` in `user.nix` to your release, for example `"ubuntu-22.04"`. After you
upgrade the distribution, change this setting and apply again.

Before it changes anything, apply checks that every file it installs is missing or already
managed by Workbench. It does not look for other installations of the same tools, so remove
those first. For example, use one source for Docker and one for Recall.

- **Security updates:** Workbench manages the APT policy for
  [unattended upgrades](../packages/security-updates/module.nix) by default.
- **Graphics:** Alacritty enables the [graphics module](../packages/graphics/module.nix), so that
  programs from Nix can use Intel and AMD GPUs. The proprietary NVIDIA driver is not supported.
- **Codecs:** the desktop profile adds H.264, H.265 and AAC support to Ubuntu's own media players.
  To leave it out, set `programs.codecs.enable = false;`.
- **Docker:** membership in the Docker group is equivalent to root access.
- **Parallel builds:** bootstrap lets Nix run one build for every four processor cores. To change
  that, edit `max-jobs` in `~/.config/nix/nix.conf`.

### tmux

The tmux server starts through the `tmux.socket` user unit and gets your login environment.

- Before the first apply, end any tmux server that runs outside systemd. You cannot reach its
  sessions afterwards.
- If tmux cannot attach to a running server after an upgrade, restart `tmux.service`. This ends its
  sessions.
- Run Workbench outside tmux when you remove the tmux module or uninstall.

### Recall

- Recall needs a systemd user session. Sign out and back in after the first apply, so that GNOME
  finds the extension.
- To keep a standalone installation, set `programs.recall.enable = false;`. Otherwise remove it
  with its own uninstaller first.
- Workbench uses sudo to grant `CAP_SYS_PTRACE` to a private copy of the hotkey program.

### Passwordless sudo

**This lets every process that runs as your user execute any command as root**, including plugins,
coding agents and scripts. Workbench does not need it, and all profiles leave it off. A shared
module can turn it on for every machine that imports it.

```nix
programs.passwordless-sudo.enable = true;
```

- Workbench only manages `/etc/sudoers.d/99-workbench` and refuses to replace a different file.
- To check the rule, run `sudo --reset-timestamp --non-interactive /usr/bin/id --user`. It prints
  `0`.
- To revoke the rule, set the option to false and apply again. Other sudo policies stay in effect.

## Test in a virtual machine

Try your configuration in a disposable Ubuntu VM. Run these commands from the root of your
configuration on x86-64 Linux with access to `/dev/kvm`.

- `nix run .#test` applies your configuration twice, reboots, runs the healthchecks and
  uninstalls. This can download several gigabytes.
- `nix run .#vm` opens a shell in the VM with the `check`, `apply`, `healthcheck` and `uninstall`
  commands. Exit to discard the VM. If it hangs, press Ctrl-A and then X.

To save time, leave programs with large downloads out of the VM. To test something else, add a
[healthcheck](modules.md#healthchecks).

```nix
testing.disabledPrograms = [ "chromium" "codex" ];
```

- The VM starts with a fresh user and a copy of `overrides/`. It has no graphical session.
- Its keyring holds dummy values, so logins fail there. It does not connect NetBird or clone
  repositories.
- **Only run configurations that you trust.** The VM can read the Nix store of your machine.
