# Workbench

Build an Ubuntu 26.04 x86-64 workstation from a personal Nix flake. Nix manages the user profile,
GNU Stow links editable dotfiles, and Bash handles Ubuntu and application setup.

## Start

Use a regular account with sudo. If you need Nix or flakes, run `./bootstrap.sh` in a Workbench
checkout, then open a new login shell. On a fresh machine, bootstrap uses APT for missing
certificates, curl and xz before installing Nix. With Nix already installed, it skips APT.

Choose a template and run the commands in an empty directory. Replace `#desktop` with your choice.

| Template | Profiles |
| --- | --- |
| `#desktop` | `minimal`, `developer`, `desktop` |
| `#developer` | `minimal`, `developer` |
| `#infra` | `minimal`, `infrastructure` |

```bash
nix flake init --template github:altayatalayy/workbench#desktop
nix run .#install
```

To try a local checkout, use `/absolute/path/to/workbench#desktop` and set `inputs.workbench.url` in
the generated flake to `git+file:///absolute/path/to/workbench`. Running `nix run .#install` in
the framework checkout itself selects all four profiles.

## Choose profiles

Edit the `modules` list in `flake.nix`. Each profile works on its own.

| Profile | Includes |
| --- | --- |
| `minimal` | Zsh, Git, Git LFS, ripgrep, jq and system utilities |
| `developer` | Neovim, tmux, direnv, Docker Engine, Compose, Buildx and AI tools |
| `desktop` | Alacritty, Hack Nerd Font, Zsh and Recall with GNOME integration |
| `infrastructure` | Bitwarden CLI, BWS, GitHub CLI and NetBird |

```nix
modules = [
  workbench.profiles.minimal
  workbench.profiles.developer
  workbench.modules.fonts
  ./user.nix
];
```

Use `user.nix` to add packages, override profile defaults and select custom dotfiles.

```nix
{ pkgs, ... }:
{
  packages = [ pkgs.fd ];
  programs.ai = false;
  dotfiles.personal = "dotfiles";
  dotfiles.git = "private/dotfiles";
}
```

Each path ends in `dotfiles` and mirrors your home directory. Create the directories you specify.
Set an entry to `null` to omit its links. Keep Nix files tracked if you use Git.

## Projects and Git

Set your default Git identity and preferences in `dotfiles/.config/git/user.config`.
To override them by directory, add a mapping to `user.nix` and put the named files beside
`user.config`. Configure credential helpers in those files and keep tokens out of Git.

```nix
{
  projects = {
    "projects/personal" = "personal.config";
    "clients/company" = "company.config";
    "experiments" = null;
  };
}
```

Install and update create these directories under your home. Uninstall leaves them intact.
A `null` entry only creates the directory. The default mapping is empty.
Nix generates `projects.config` from the mappings. Git reads shared defaults, then `user.config`,
then matching directories from parent to child. Repository settings take precedence.

## Manage

Run these commands from the same configuration directory. Keep it in place while installed.

- `nix run .#install` applies configuration and profile changes. It enables Ubuntu security
  updates. Docker adds you to the root-equivalent `docker` group. NetBird installs a system service.
  Sign out and back in for desktop and group changes.
- `nix run .#update` refreshes the lock file, user packages, links and application hooks.
  Run install again for host changes. Recall requires sudo for its hotkey.
- `nix run .#uninstall` cleans managed applications and links and removes the user profile.
  Nix, Ubuntu settings, system packages, credentials, application data and the checkout remain.

Workbench copies missing default groups into `packages/<name>/dotfiles` once. Edit and version
these copies in your own repo. Updates preserve edits. If Stow reports conflicts, move the listed
files aside and retry. Neovim requires the whole `~/.config/nvim` directory.

See [authentication and custom modules](MODULES.md) for BWS, GitHub, NetBird and lifecycle hooks.

## Test

Run `nix flake check` for formatting, lint, module, secret, Stow and hook checks.
Run `bash tests/container.sh` for the offline Ubuntu lifecycle test or add `online` to download
real plugins and AI tools.
