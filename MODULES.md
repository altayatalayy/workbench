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

Enabling a coding agent installs the pinned
[engineering standards](https://github.com/altayatalayy/engineering-standards)
at `~/.config/engineering-standards/coding-guidelines.md`. Each enabled agent receives the
same text at its default global path.

| Agent | Instructions |
| --- | --- |
| Codex | `~/.codex/AGENTS.md` |
| Claude Code | `~/.claude/CLAUDE.md` |
| GitHub Copilot CLI | `~/.copilot/copilot-instructions.md` |

Set `programs.engineering-standards.text = builtins.readFile ./guidelines.md;` in `user.nix`
to replace the text for all agents. To keep your own instruction files, set
`programs.engineering-standards.enable = false;` or skip one file with `dotfiles.codex = null;`.

The active Nix profile retains the generated files across garbage collection.
Run `nix run .#update` to take the revision pinned by the latest Workbench.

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
For settings that require `$HOME`, a [renderer](packages/direnv/default.nix) can write a Stow
group to its first argument. Keep credentials out of both forms.
Use `ubuntu.packages` for system packages. For runtime credentials, see
[GitHub CLI](packages/github/default.nix) for an example of `secrets.withSecrets`.

To register a provider, follow [keyring](packages/keyring/provider.nix). Its entry under
`secretProviders` defines the reference type, runtime inputs, scripts, lookup command and
provisioning commands. Only referenced providers get hooks.

Define a repeatable Bash `install()` and optional `update()` and `clean()` functions.
Hooks run after packages and links are active, in dependency order. Only install and update receive
secrets. Update runs install for new or unfinished hooks.
Cleanup runs in reverse order using the previous generation.

Use `runtimeEnv` for nonsecret strings, `WORKBENCH` for the profile path, `WORKBENCH_RECORDS` for
ownership records and `fail 'message'` to stop on errors.

Run `nix flake check` and `bash tests/container.sh` from the Workbench checkout to test changes.
