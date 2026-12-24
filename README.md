# Workbench

Set up and manage your development environment with a personal Nix flake and editable dotfiles.

## Supported platforms

- Ubuntu 20.04, 22.04, 24.04 and 26.04 (x86-64)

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
`overrides/.config/git/user.config`. Then apply your configuration.

```bash
nix run .#apply
```

The first run asks for a password that protects your [backups](MODULES.md#backups).
Sign out and back in to apply group and desktop changes.

## Manage

Keep your configuration directory in place and run commands from it.

- `nix run .#test` checks your configuration in a clean Ubuntu VM.
  In the Workbench checkout it runs the [lifecycle suite](MODULES.md#testing-workbench).
  See [VM tests](MODULES.md#testing-your-configuration) for full installation and interactive use.
- `nix run .#check` builds the configuration and checks host prerequisites and dotfile
  conflicts without activating it. It does not test credentials or run install hooks.
- `nix run .#backup` and `nix run .#restore` save and restore application data. Workbench also backs
  up every day to `~/workbench-backups`. See [backups](MODULES.md#backups).
- `nix run .#apply` makes the machine match your configuration. If it stops with an error,
  fix the cause and run it again.
- `nix flake update --refresh` fetches new versions. Apply them with `nix run .#apply`.
- `nix run .#uninstall` removes the profile, links and managed system files.
  Nix, system packages, host settings, coding agents, Neovim plugins and personal files remain.

To override a dotfile, mirror its path under `overrides/` and apply again.
For example, `overrides/.config/nvim/init.lua` replaces the default Neovim entry file.
