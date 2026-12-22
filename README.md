# Workbench

Set up and manage your development environment with a personal Nix flake and editable dotfiles.

## Supported platforms

- Ubuntu 24.04 and 26.04 (x86-64)

## Install

Choose a template and a new directory for your Git repository.
Run as a regular user with sudo and curl.

| Template | Best for |
| --- | --- |
| `developer` | Terminal-based development and containers |
| `desktop` | The developer setup plus desktop apps and integrations |
| `full` | The desktop setup plus credential management and GitHub access |

```bash
curl -fsSL https://raw.githubusercontent.com/altayatalayy/workbench/main/bootstrap.sh \
  | bash -s -- desktop ~/projects/personal/dotfiles

cd ~/projects/personal/dotfiles
```

Edit [your settings](MODULES.md) in `user.nix` and set your Git identity in
`overrides/.config/git/user.config`. Then run the installer.

```bash
nix run .#install
```

Sign out and back in to apply group and desktop changes.

## Manage

Keep your configuration directory in place and run commands from it.

- `nix run .#install` applies your configuration changes.
- `nix run .#update` refreshes the flake inputs and applies the new generation.
- `nix run .#uninstall` removes the profile, links and managed system files.
  Nix, system packages, host settings, coding agents, Neovim plugins and personal files remain.

To override a dotfile, mirror its path under `overrides/` and rerun install.
For example, `overrides/.config/nvim/init.lua` replaces the default Neovim entry file.
