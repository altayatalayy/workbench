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

  projects = {
    "projects/work" = "work.config";
    "experiments" = null;
  };
}
```

Set a dotfile group to `null` to skip its defaults while keeping the program installed.
Files under `overrides/` stay editable. Removing an override restores the default on the next
install or update. Neovim generates its own plugin lockfile locally.

Install and update create project directories under `$HOME`. Uninstall preserves them.
Put `work.config` beside `overrides/.config/git/user.config`. Workbench generates `projects.config`
so Git loads matching files after `user.config`, parent before child. A `null` mapping only creates
the directory.

## Custom modules

Add `imports = [ ./modules/client ];` to `user.nix`. In `modules/client/default.nix`, declare
only what the application needs. This example uses the tmux and secrets modules.

```nix
{ pkgs, ... }:
{
  packages = [ pkgs.httpie ];
  dotfiles.client = ./dotfiles;

  hooks.client = {
    script = ./client.sh;
    after = [ "tmux" ];
    runtimeInputs = [ pkgs.curl ];
    secrets.CLIENT_TOKEN = "33333333-3333-3333-3333-333333333333";
  };
}
```

Module dotfiles mirror `$HOME` and enter the Nix store. Two modules cannot claim the same file.
Use only BWS secret IDs in Nix. Use `ubuntu.packages` for system packages.

Define a repeatable Bash `install()` and optional `update()` and `clean()` functions.
Hooks run after packages and links are active, in dependency order. Only install and update receive
secrets. Cleanup runs in reverse order using the previous generation.

Use `runtimeEnv` for nonsecret strings, `WORKBENCH` for the profile path, `WORKBENCH_RECORDS` for
ownership records and `fail 'message'` to stop on errors.

Run `nix flake check` and `bash tests/container.sh` from the Workbench checkout to test changes.
