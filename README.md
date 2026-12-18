# Workbench

Set up an Ubuntu 26.04 x86-64 workstation with a personal Nix flake and editable GNU Stow dotfiles.

## Install

Use a regular account with sudo. If you need Nix or flakes, run `./bootstrap.sh` from a Workbench
checkout and open a new login shell.

Choose a template and initialize it in an empty directory. All three include Zsh, Git and CLI tools.

| Template | Adds |
| --- | --- |
| `#desktop` | Everything in `#developer` plus Alacritty, Hack Nerd Font, Recall and Chromium |
| `#developer` | Neovim, tmux, direnv, Docker, Compose, Buildx and AI tools |
| `#infra` | Bitwarden CLI, BWS, GitHub CLI and NetBird |

```bash
nix flake init --template github:altayatalayy/workbench#desktop
```

Edit [your settings](MODULES.md) in `user.nix` and set your Git identity in
`overrides/.config/git/user.config`.
For `#infra`, follow the [optional credentials setup](templates/infra/user.nix) in `user.nix`.

```bash
nix run .#install
```

The desktop profile installs Chromium via Snap and sets it as the default in a desktop session.
Set `programs.chromium.defaultBrowser = false;` to keep your current browser.

Install enables Ubuntu security updates. Docker grants root-equivalent group access and NetBird
installs a system service when selected. Sign out and back in to apply group and desktop changes.

## Manage

Keep your configuration directory in place and run commands from it.

- `nix run .#install` applies [configuration](MODULES.md), profile and host changes.
- `nix run .#update` refreshes the lock file, packages, links and hooks.
  Changed host settings apply automatically. Host setup and Recall need sudo.
- `nix run .#uninstall` removes the user profile and managed links and runs cleanup hooks.
  Nix, system packages, host settings, credentials, data and your checkout remain.

Mirror your home directory under `overrides/`. For example, `overrides/.config/nvim/init.lua`
replaces just that file. Other defaults still receive updates. Rerun install after adding or
removing files. If Stow reports conflicts, move the listed unmanaged files aside and retry.
