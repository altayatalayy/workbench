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
curl --fail --silent --show-error --location \
  https://raw.githubusercontent.com/altayatalayy/workbench/main/bootstrap.sh \
  | bash -s -- desktop ~/projects/personal/dotfiles

cd ~/projects/personal/dotfiles
```

Edit [your settings](docs/configuration.md) in `user.nix` and set your Git identity in
`overrides/.config/git/user.config`. Then apply your configuration.

```bash
nix run .#apply
```

The first run asks for a password that protects your [backups](docs/backups.md).
Sign out and back in to apply group and desktop changes.

## Manage

Keep your configuration directory in place and run commands from it.

- `nix run .#apply` makes the machine match your configuration. It first checks that nothing
  is in the way, then installs and runs the [healthchecks](docs/modules.md#healthchecks). If it
  stops with an error, fix the cause and run it again.
- `nix run .#check` runs only that first step. It lists every conflict and changes nothing.
- `nix run .#healthcheck` checks that the installed packages work.
- `nix run .#test` installs and checks your configuration in a
  [disposable Ubuntu VM](docs/configuration.md#test-in-a-virtual-machine).
- `nix run .#backup` and `nix run .#restore` save and restore application data. Workbench also backs
  up every day to `~/.local/share/workbench/backups`. See [backups](docs/backups.md).
- `nix flake update --refresh` fetches new versions. Apply them with `nix run .#apply`. See
  [updates](docs/updates.md). Apply drops versions older than 30 days. To free their disk space, run
  `nix store gc`.
- `nix run .#uninstall` removes the profile, links and managed system files.
  Nix, system packages, coding agents, Neovim plugins and personal files remain.

To override a dotfile, mirror its path under `overrides/` and apply again.
For example, `overrides/.config/nvim/init.lua` replaces the default Neovim entry file.

## Documentation

- [Configure Workbench](docs/configuration.md): programs, dotfiles, repositories and host settings
- [Authentication](docs/authentication.md): tokens and accounts for GitHub, Bitwarden and NetBird
- [Updates](docs/updates.md): get new versions, review them and undo an update
- [Backups](docs/backups.md): save, copy and restore application data
- [Write modules](docs/modules.md): your own packages, services, hooks and healthchecks
- [Develop Workbench](docs/development.md): source layout and tests
