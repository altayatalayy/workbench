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

Edit `user.nix` to override defaults. See [all options](lib/options.nix) and the
[infra template](templates/infra/user.nix) for GitHub and NetBird authentication.

```nix
{ pkgs, ... }:
{
  packages = [ pkgs.fd ];
  programs.ai = false;
  dotfiles.tmux = null;

  git.directories = {
    "projects/work" = {
      config = "work.config";
      profile = "work";
    };
    experiments = { };
  };
}
```

Set a dotfile group to `null` to skip its defaults while keeping the program installed.
Files under `overrides/` stay editable. Removing an override restores the default on the next
install or update. Neovim generates its own plugin lockfile locally.

Install and update create project directories under `$HOME`. Uninstall preserves them.
Put `work.config` beside `overrides/.config/git/user.config`. Workbench generates `projects.config`
so Git loads matching files after `user.config`, parent before child. Both fields are optional.

## Authentication

The infrastructure profile includes BWS. Each secret specifies a machine account name and a
secret UUID. Install and update prompt for missing tokens once per account. Unlock your Secret
Service keyring first. To rotate a token, run `nix run .#secret -- provision work`.
Workbench checks access to every configured secret for that account before saving the token.
It ignores `BWS_ACCESS_TOKEN` because the variable does not identify an account.

- GitHub CLI prefers `GH_TOKEN` or `GITHUB_TOKEN`, then the most specific directory profile in
  `git.github.secrets`, then `default`, then native login. A failed lookup stops the command.
  Use `gh auth login` to manage native credentials.
- NetBird uses `netbird.secrets.default` only during install. Otherwise run `sudo netbird up`.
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
    secrets.CLIENT_TOKEN = {
      account = "work";
      id = "33333333-3333-3333-3333-333333333333";
    };
  };
}
```

Module dotfiles mirror `$HOME` and enter the Nix store. Two modules cannot claim the same file.
Use `ubuntu.packages` for system packages. For runtime credentials, see
[GitHub CLI](packages/github/default.nix) for an example of `secrets.withSecrets`.

Define a repeatable Bash `install()` and optional `update()` and `clean()` functions.
Hooks run after packages and links are active, in dependency order. Only install and update receive
secrets. Update runs install for new or unfinished hooks.
Cleanup runs in reverse order using the previous generation.

Use `runtimeEnv` for nonsecret strings, `WORKBENCH` for the profile path, `WORKBENCH_RECORDS` for
ownership records and `fail 'message'` to stop on errors.

Run `nix flake check` and `bash tests/container.sh` from the Workbench checkout to test changes.
