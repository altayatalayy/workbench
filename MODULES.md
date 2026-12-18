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
  packages = [ pkgs.fd ];
  programs.copilot.enable = false;

  programs.zsh.disabledConfig = [ "prompt.zsh" ];
  programs.zsh.extraConfig = [ "personal.zsh" ];
  programs.git.extraConfig = [ "user.config" ];

  directories = [ "documents" ];
  programs.direnv.trustedDirectories = [ "projects/work" ];
}
```

- The developer profile enables Claude Code, Codex and Copilot. All starter
  templates disable Claude Code in `user.nix`.
- For `shell`, `zsh`, `tmux`, `alacritty` and `git`, Workbench generates the entry file.
  It omits disabled defaults and loads extras in list order. Put extra files under
  `overrides/.config/<program>/`, for example `overrides/.config/zsh/personal.zsh`.
- Replace any file by mirroring its path under `overrides/`. Set `dotfiles.tmux = null;`
  to skip the whole tmux group and TPM setup.
- Directory paths are relative to home. GitHub profiles and direnv trust also create their
  directories on install and update. Uninstall keeps them.

For per-directory Git settings, add native includes to `overrides/.config/git/user.config`
and place `work.config` beside it. GitHub CLI selects credentials independently through
`programs.github.profiles` in the [full template](templates/full/user.nix).

```gitconfig
[includeIf "gitdir:~/projects/work/"]
    path = work.config
```

**Trust is off by default.** Adding a trusted directory lets any current or future `.envrc` in
that directory or its subdirectories run without approval, including changes from collaborators.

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

Use one provider per secret. See the [full example](templates/full/user.nix).

- `keyring` stores a named value in the desktop Secret Service keyring.
- `bws` reads a UUID at runtime using a named account. Enable `programs.bws.enable` or use
  the integrations profile. Workbench validates each account token against its configured
  secrets before storing it in the keyring. It ignores ambient `BWS_ACCESS_TOKEN`.

Unlock the keyring before install or update. Enter missing values at the hidden prompts.
Uninstall leaves credentials intact. To rotate an entry, run one of these commands.

```bash
nix run .#secret -- provision bws work
nix run .#secret -- provision keyring github-personal
```

- GitHub CLI prefers `GH_TOKEN` or `GITHUB_TOKEN`, then the most specific directory profile in
  `programs.github.secrets`, then `default`, then native login. A failed lookup stops the command.
  Use `gh auth login` to manage native credentials.
- The full template disables NetBird. To use it, set `programs.netbird.enable = true;`
  and configure `programs.netbird.secrets.default` or run `sudo netbird up` after installation.
- Without secrets, Workbench skips provisioning and installs the original tools.

## Host settings

Bootstrap sets `platform` in `user.nix` to `"ubuntu-24.04"` or `"ubuntu-26.04"` (the default).
After a distribution upgrade, change this setting and rerun `nix run .#install`.
Nix selects the CPU architecture and rejects incompatible modules. Activation verifies the host.
Workbench can switch an unchanged Docker source between supported releases. Review any local
edits or conflicting repository keys before retrying.

Install and update repair missing packages, group membership and inactive services.
Uninstall leaves system packages, repositories, groups and security settings in place.

- [Security updates](packages/security-updates/module.nix) manages the APT policy by default.
- The Docker group grants root-equivalent access. Review the [Docker module](packages/docker).
- Recall requires a systemd user session and the default `XDG_DATA_HOME`. Keep an existing
  standalone installation by setting `programs.recall.enable = false;` in `user.nix`.
  Otherwise remove it with its own uninstaller first. Workbench uses sudo to grant
  `CAP_SYS_PTRACE` to a private hotkey copy when needed. Sign out and back in for GNOME to
  discover the extension.

## Custom modules

Add `imports = [ ./modules/client ];` to `user.nix`. In `modules/client/default.nix`, declare
only what the application needs. This example uses the tmux and BWS modules.

```nix
{ pkgs, ... }:
{
  packages = [ pkgs.httpie ];
  dotfiles.client = ./dotfiles;

  hooks.client = {
    script = ./client.sh;
    after = [ "tmux" ];
    runtimeInputs = [ pkgs.curl ];
    secrets.CLIENT_TOKEN.bws = {
      account = "work";
      id = "33333333-3333-3333-3333-333333333333";
    };
  };
}
```

Module dotfiles mirror `$HOME` and enter the Nix store. Two modules cannot claim the same file.
For settings that require `$HOME`, a [renderer](packages/direnv/module.nix) can write a Stow
group to its first argument. Keep credentials out of both forms.
For runtime credentials, see
[GitHub CLI](packages/github/module.nix) for an example of `secrets.withSecrets`.

To register a provider, follow [keyring](packages/keyring/provider.nix). Its entry under
`secretProviders` defines the reference type, runtime inputs, scripts, lookup command and
provisioning commands. Only referenced providers get hooks.

Define a repeatable Bash `install()` and optional `update()` and `clean()` functions.
Hooks run after packages and links are active, in dependency order. Only install and update receive
secrets. Update runs install for new or unfinished hooks.
Cleanup runs in reverse order using the previous generation.

Use `runtimeEnv` for nonsecret strings, `WORKBENCH` for the profile path, `WORKBENCH_RECORDS` for
ownership records and `fail 'message'` to stop on errors.

### System dependencies

Declare host packages and services inside the enabled module. Restrict releases with
`supportedPlatforms` and architectures with `supportedSystems` when needed.

```nix
{ platforms, ... }:
{
  supportedPlatforms.client = platforms.ubuntu;
  systemPackages = [ "openssh-server" ];
  systemd.system.units = [ "ssh.socket" ];
}
```

[Docker](packages/docker/module.nix) shows how to declare conflicts and a signed APT repository.
Workbench fetches the key using its URL and hash. Source files can use `@codename@` and
`@architecture@` for the release and Debian architecture.

Declare snaps with `snap.packages = [ "chromium" ];`. Workbench installs snapd and missing
snaps. Snapd handles refreshes. Uninstall leaves snaps installed.

For user services, add packages containing `lib/systemd/user/` to `systemd.user.packages`.
Map unit names to their target in `systemd.user.units`. Use `null` for units started on demand.
[Recall](packages/recall/module.nix) shows both forms. Workbench links the selected units,
restarts changed services and stops departing units before unlinking them.

### Testing

Run `nix flake check` and `bash tests/container.sh` from the Workbench checkout.
The offline suite tests each supported Ubuntu release and simulates privileged operations.
The optional `bash tests/container.sh online` downloads vendor tools, including Claude Code.
