# Workbench

Workbench manages one personal Ubuntu 26.04 x86-64 desktop. Run each command from the root of a
permanent, writable checkout. Use your desktop account and the default Ubuntu XDG directories.

## Install

1. Open a shell outside any project development environment. Check your network and sudo access.
2. Run `./bootstrap.sh` to install missing download tools and enable Nix flakes. Bootstrap uses
   the existing Nix installation or checks the official installer's checksum and installs Nix
   in multi-user mode.
3. Open a new login shell in the checkout and run `nix run .#install`.
4. Sign out and back in so GNOME can find the applications, fonts and shell environment.

Alacritty and tmux use Workbench Zsh. The account login shell stays unchanged. To use the
environment in an existing Bash session, run `source ~/.config/shell/env.sh`.

## Ownership

- Nix builds the user environment from `flake.lock`. The link at `~/.local/state/workbench/profile`
  keeps it separate from the default profile. Only bws has an unfree package exception.
- GNU Stow links the application files in `packages/*/dotfiles` from the checkout. Edit them there.
  Keep the checkout and `~/.local/state/workbench` in place until you uninstall Workbench.
- APT supplies host integration. The `90workbench` policy enables daily unattended upgrades with
  Ubuntu's security origins and disables automatic reboots.
- TPM manages tmux plugins. Neovim uses vim.pack, Tree-sitter and Mason. Start Neovim after
  direnv activates the project so its tools take precedence. Use `:Mason` for extra fallback tools.
- Workbench uses the official [Codex](https://developers.openai.com/codex/cli/),
  [Claude Code](https://code.claude.com/docs/en/setup) and
  [Copilot CLI](https://docs.github.com/en/copilot/how-tos/set-up/install-copilot-cli)
  installers for missing tools. Vendor tools, TPM and Mason update independently of `flake.lock`.

## Local settings

Keep credentials outside the checkout. Authenticate the AI tools, GitHub CLI and Bitwarden
separately. Use `~/.config/zsh/local.zsh` for local shell settings.

| Setting | Location or requirement |
| --- | --- |
| Git identities | `~/.config/git/personal.config` and `~/.config/git/work.config` |
| Other Git settings | `~/.config/git/local.config` |
| unlock_vault | Secret Service entries for the client ID, client secret and password |
| get_access_token | Set `BWS_ITEM` to a vault item ID and unlock the vault. |
| new_ticket | Set `TICKET_REPO` and `AZURE_DEVOPS_ORG` and configure the Azure DevOps CLI. |

Use the Secret Service attribute name `service` with values `bitwarden-client-id`,
`bitwarden-client-secret` and `bitwarden-pass`.

Git selects identities under `~/projects/personal` and `~/projects/work`. Set an explicit identity
for other paths.

## Update and uninstall

- Run `nix run .#update` to refresh Nix inputs, rebuild the profile and update managed tools and
  plugins. Review the changes to `flake.lock` and `nvim-pack-lock.json`.
- Run `nix run .#uninstall` before moving the checkout. It removes managed links and unchanged
  AI launchers and restores original files. It preserves Nix, Ubuntu packages, the update policy,
  independently changed launchers, histories, vendor data and plugin caches.

### Recovery

- The first install saves conflicting files and linked directories under
  `~/.local/state/workbench/backup`. It saves the entire previous Neovim directory.
- If a step fails, correct the reported problem and repeat the command. A failed build preserves
  the last working profile. Later steps can leave partial changes.
- If a new local file blocks restoration, move it out of the target directory and retry uninstall.

## Repository layout

- `packages/` defines the Nix environment. Each application owns its dotfiles and any plugin
  setup. The AI installers run separately from the Nix build.
- `platforms/host.sh` selects the supported host. Ubuntu keeps shared APT logic in `ubuntu/apt.sh`
  and release settings in `ubuntu/26.04.sh`. Bootstrap and the Nix commands use the same checks.
- `lifecycle/` assembles three Nix apps. Bash handles host changes, backups, links and plugins.
  Install and update share one flow. Both remove obsolete links that still point into the checkout.
- `tests/` defines the Nix checks and integration tests.

## Development and tests

- Use `nix develop` for the development shell. It includes pre-commit and the project tools.
- Run `pre-commit install` once per checkout. The hook runs `nix flake check` before each commit.
  Run `pre-commit run --all-files` to check all files.
- Use nixfmt, shfmt, StyLua and `taplo fmt` to format Nix, shell, Lua and TOML files.
- Deadnix checks Nix bindings. ShellCheck checks shell scripts. Zsh checks its own syntax.
  yamllint checks YAML, markdownlint-cli2 checks Markdown and Taplo validates TOML.
  Pre-commit also validates its configuration.
- Run `bash tests/editor.sh` to check Neovim startup and project tool priority in a temporary home.
  It uses copies of your existing vim.pack plugins, parsers and Mason registry.
- Run `nix flake check` to check formatting, build the commands and test Stow in a temporary home.
- Run `bash tests/container.sh` with Docker to test installation, failure recovery, updates and
  removal on Ubuntu 26.04. The offline container uses real tmux and Stow. Fixtures replace
  privileged commands, Nix activation, editor synchronization and vendor downloads.
- Use a fresh desktop VM to test systemd, the graphical session, GPU support and online setup.
