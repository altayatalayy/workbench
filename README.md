# Workbench

Workbench sets up a personal **Ubuntu 26.04 x86-64** desktop with Alacritty, Zsh, tmux,
Neovim, [Recall](https://github.com/altayatalayy/recall), CLI tools and fonts.
Nix manages packages. GNU Stow links your dotfiles to this repo.

## Install

Run commands from the repository root as your regular user, outside any project development
shell. You need internet access and sudo privileges. Keep the repo in place until you uninstall.

1. Run `./bootstrap.sh` to set up Nix and enable flakes.
2. Open a new login shell and return to the repository root.
3. Run `nix run .#install`. This enables daily Ubuntu security updates and installs Docker Engine,
   Buildx and Compose system-wide from Docker’s APT repository.
4. Sign out and back in to load Recall Focus, desktop apps and fonts.
   Press **Ctrl+Shift+R** in Alacritty to open Recall.

Use `sudo docker` or follow
[Docker’s post-install steps](https://docs.docker.com/engine/install/linux-postinstall/)
to grant your account root-equivalent Docker access. Update Docker through APT.

**If files conflict**, move the listed files aside and retry. For Neovim, move the entire
`~/.config/nvim` directory. Workbench does not back up or restore files.

## Manage Workbench

- Edit dotfiles directly in [packages](packages/) under each group's `dotfiles/` directory.
- Run `nix run .#update` to update packages, Recall, plugins and AI tools and refresh dotfile links.
  Recall requires sudo to set the hotkey capability on install and update.
  Run `nix run .#install` again to apply changes to Ubuntu settings.
- Run `nix run .#uninstall` to remove everything Workbench installed except Nix and the Ubuntu
  packages and settings, then sign out and back in.

If a command fails, fix the reported error and run it again.

Workbench does not update or remove AI tools or a Recall installation that you set up yourself.
Uninstalling also keeps settings, credentials, editor history, Neovim plugins that existed before
the first install and Mason tools that you added with `:Mason`.

## Package groups

Each directory in [packages](packages/) is a group listed in
[packages/default.nix](packages/default.nix):

- `default.nix` returns the group's packages and registers its lifecycle hook with `lifecycleHook`.
  Pass `runtimeInputs` and `runtimeEnv` to give the hook its tools and variables.
- `lifecycle.sh` defines `install()`, `update()` and `clean()`. Use `:` for unused functions.
  Hooks run again after a failure, so each function must be safe to repeat.
- `dotfiles/` is optional and mirrors your home directory.

The profile exposes hooks in `share/workbench/lifecycle/`. Workbench runs them in name order and
stops at the first failure:

| Command | Order |
| --- | --- |
| `install` | Install the Nix profile, link dotfiles, run `install()` |
| `update` | Update the Nix profile, link dotfiles, run `update()` |
| `uninstall` | Run `clean()`, unlink dotfiles, remove the Nix profile |

Hooks receive the XDG base directories, `WORKBENCH` (the profile) and `WORKBENCH_RECORDS`, a
directory for tracking what the group installed. Workbench deletes the records after `clean()`.
Uninstall Workbench before you delete a group that manages files outside Nix.

## Test

- `nix flake check` runs the linters and the offline hook and dotfile tests.
- `bash tests/container.sh` tests the commands in an offline Ubuntu container.
- `bash tests/container.sh online` downloads and tests the real plugins and AI tools.
