# Workbench

Workbench sets up a personal **Ubuntu 26.04 x86-64** desktop with Alacritty, Zsh, tmux,
Neovim, CLI tools and fonts. Nix manages packages. GNU Stow links your dotfiles to this repo.

## Install

Run commands from the repository root as your regular user, outside any project development
shell. You need internet access and sudo privileges. Keep the repo in place until you uninstall.

1. Run `./bootstrap.sh` to set up Nix and enable flakes.
2. Open a new login shell and return to the repository root.
3. Run `nix run .#install`. This enables daily Ubuntu security updates and installs Docker Engine,
   Buildx and Compose system-wide from Docker’s APT repository.
4. Sign out and back in so desktop apps and fonts are available.

Use `sudo docker` or follow
[Docker’s post-install steps](https://docs.docker.com/engine/install/linux-postinstall/)
to grant your account root-equivalent Docker access. Update Docker through APT.

**If files conflict**, move the listed files aside and retry. For Neovim, move the entire
`~/.config/nvim` directory. Workbench does not back up or restore files.

## Manage Workbench

- Edit dotfiles directly in [packages](packages/) under each application's `dotfiles/` directory.
- Run `nix run .#update` to update packages, plugins and AI tools and refresh dotfile links.
  Run `nix run .#install` again to apply changes to Ubuntu settings.
- Run `nix run .#uninstall` to remove dotfile links and the Workbench profile, then sign out
  and back in. Nix, Ubuntu packages and settings, AI tools and application data remain.
