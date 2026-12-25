# Write modules

A module declares what an application needs, and Workbench installs and removes it. Add
`imports = [ ./modules/client ];` to `user.nix` and put the module in `modules/client/default.nix`.

```nix
{ pkgs, ... }:
{
  packages = [ pkgs.httpie ];
  dotfiles.client = ./dotfiles;
  ubuntu.apt.packages = [ "openssh-server" ];
  healthchecks.client.script = "http --version";
}
```

The files in `./dotfiles` mirror your home directory. Two modules cannot provide the same file.
Keep credentials out of them, because every user can read the Nix store.

## Share settings between configurations

Run Workbench from one checkout per machine. To reuse your personal settings at work, export them
as a module of your personal flake.

```nix
workbench.lib.mkWorkbench { inherit modules; } // {
  workbenchModule = {
    imports = modules;
    overrides = [ ./overrides ];
  };
}
```

In the work flake, set `inputs.workbench.follows = "personal/workbench";` to share one version.
Then import the module next to your work settings.

```nix
workbench.lib.mkWorkbench {
  dependencies = { inherit tools; };
  modules = [
    personal.workbenchModule
    (workbench.lib.discoverPackages ./packages)
    ./user.nix
  ];
}
```

- `dependencies` gives modules other flake inputs through their `dependencies` argument.
- `discoverPackages` imports every `module.nix` and declares `programs.<directory>.enable` for it.
  Use unique directory names and wrap the settings in
  `lib.mkIf config.programs.<directory>.enable`.
- Use `lib.mkDefault` for settings that another module may replace.
- `overrides` lists directories in increasing priority. The `overrides/` of the active checkout
  always wins. Do not list it in the configuration that owns it, only in the exported module.
  Listed directories enter the Nix store, so keep secrets out of them.
- Commit changes in the personal flake and update its input in the work flake to use them there.

## System dependencies

Settings under `ubuntu` only apply on Ubuntu. Use `supportedPlatforms` and `supportedSystems` to
reject machines that the module does not support.

```nix
{ lib, platform, platforms, ... }:
{
  supportedPlatforms.client = platforms.ubuntu;
  ubuntu.apt.packages = [
    "openssh-server"
  ]
  ++ lib.optional (lib.versionOlder platform.version "24.04") "client-legacy";
  ubuntu.snap.packages = [ "client" ];
  systemd.system.units = [ "ssh.socket" ];
}
```

- Workbench installs what is missing. Uninstall leaves packages, repositories and groups in place.
- For a signed APT repository, follow [Docker](../packages/docker/module.nix). The source file can
  use `@codename@` and `@architecture@`. After a distribution upgrade, apply replaces the previous
  source unless you edited it.
- Every apply enables and starts the listed system units if necessary.

## User services

Add packages that contain `lib/systemd/user/` to `systemd.user.packages`. Map each unit in
`systemd.user.units` to its target, or to `null` if something else starts it.
[Recall](../packages/recall/module.nix) shows both forms.

To write units yourself, put them in a `systemd/` directory next to the module.
`utils.userUnits ./systemd { tool = lib.getExe pkgs.hello; }` packages them and replaces `@tool@` in
each file. The [backup module](../packages/backup/module.nix) is a complete example.

Apply starts units that have a target and stops units that leave the configuration. It never
restarts a running unit, because that could end your terminal. A changed unit switches after a
reboot. For anything but a socket, apply also prints the command that restarts it now.

## System files

Use `systemFiles` for files under `/etc` that belong to root. Paths are relative to `/etc`.

```nix
systemFiles."systemd/system/example.service" = {
  source = "${package}/lib/systemd/system/example.service";
  activation = "enable";
};

systemFiles."NetworkManager/dispatcher.d/90-example" = {
  source = "${package}/lib/NetworkManager/dispatcher.d/90-example";
  mode = "0755";
  after = [ "systemd/system/example.service" ];
};
```

- Workbench refuses to replace symlinks, files that it does not manage and files that you edited.
- `mode` is `0644` unless you set it to `0755`.
- Systemd units need an `activation`: `enable` starts the unit now and at every boot, `start`
  restarts it on every apply, and `manual` only loads it.
- Files install after the ones in `after` and are removed before them.
- Files under `tmpfiles.d` take effect during apply and at every boot. List the paths that they
  create in `creates`, so that apply checks them for conflicts and uninstall removes them.
- `onRemove` cleans up after the unit stops and before its file goes. It can run more than once. It
  runs as your user and can call sudo.

## Hooks

Use a hook for what no other setting covers, for example a
[file with an absolute home path](../packages/direnv/hook.sh).

```nix
{ config, pkgs, ... }:
{
  hooks.client = {
    script = ./client.sh;
    runtimeInputs = [ pkgs.curl ];
    environment.CLIENT_URL = "https://client.example";
    secrets.CLIENT_TOKEN.bws = {
      profile = config.programs.bws.profiles.work.ref;
      id = "33333333-3333-3333-3333-333333333333";
    };
  };
}
```

The script defines `install()`. The other functions are optional.

- `install()` runs on every apply, after packages, dotfiles and services. It must recover when an
  earlier run stopped halfway.
- `clean()` runs when the module leaves the configuration and on uninstall. It must only remove what
  `install()` added.
- `check_clean()` runs before apply or uninstall changes anything. It must fail if `clean()` cannot
  finish, and change nothing.

Keep these rules in mind:

- Return early from `install()` when nothing is missing. Then call `load_secrets`, which asks for
  missing secrets and exports them.
- Call `fail 'message'` to stop with an error. Workbench does not undo earlier changes of the
  script.
- Put plain values in `environment`. All functions get them, but only `install()` can read secrets.
- `WORKBENCH` is the path of the installed profile. Store records of what you added in the
  directory `WORKBENCH_RECORDS`.
- Set `after = [ "name" ];` to run after another hook. Cleanup runs in reverse.
- `clean()` comes from the version that apply replaces. When a new version stops using a file, its
  `install()` removes the old one.

## Healthchecks

Apply and `nix run .#healthcheck` check that the enabled packages work. Workbench checks declared
services on its own. For anything else, add a script.

```nix
{ lib, ... }:
{
  healthchecks.notes.script = "notes --version";
  healthchecks.recall = lib.mkForce null;
}
```

- A script fails when any of its commands fails. Use `fail 'message'` to explain the problem and
  `runtimeInputs` to add tools.
- It runs on real machines, so it must not change anything.
- It must pass right after the first apply, before the next login. Leave out remote logins and
  anything that needs a new desktop session.
- Definitions of the same script add up. Use `lib.mkForce` to replace one, or `null` to omit it.

## Profiles and secrets

- To give a command [profiles](authentication.md), follow
  [GitHub CLI](../packages/github/module.nix). Declare `programs.<name>.profiles` with
  `secretOptions.profiles` and add a `wrappers.<name>` entry.
- To add a secret provider, follow [keyring](../packages/keyring/module.nix). Its `resolve`
  function returns the commands that read and store a value. The `get` command prints the value
  on stdout on success. Exit with 3 only for a missing entry. For other failures, explain the
  problem on stderr and exit with 1.

To save application data, add a [backup](backups.md#settings).
