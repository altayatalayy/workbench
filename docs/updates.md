# Updates

Your `flake.lock` pins the version of every input, such as Workbench and nixpkgs. Apply installs
exactly these versions and never changes them. Updating is a separate step that you can review and
commit.

| You changed | Next step |
| --- | --- |
| The content of a file that is already in `overrides/` | None. Reload the program. |
| Files added to or removed from `overrides/` | `nix run .#apply` |
| `user.nix` or a module | `nix run .#apply` |
| Nothing, but you want newer versions | Update the inputs as described below |

Nix ignores new files until you run `git add`.

## Update the inputs

Start from a committed configuration.

1. Fetch the new versions with `nix flake update --refresh`. To update a single input, add its name,
   for example `nix flake update workbench --refresh`. Nix only warns about a misspelled name, so
   check that `flake.lock` changed.
2. List the packages that would change. This installs nothing.

   ```bash
   nix build .#default --no-link
   nix store diff-closures ~/.local/state/workbench/profile .#default
   ```

3. For a large update, test it in a [virtual machine](configuration.md#test-in-a-virtual-machine)
   with `nix run .#test`.
4. Run `nix run .#apply`, then commit `flake.lock`.

Apply does not restart running user services. It prints the command for each service that changed.

## Update a shared configuration

A configuration that
[imports another one](modules.md#share-settings-between-configurations) pins a commit of it. Update
them in order:

1. In the shared configuration, update `workbench` and commit `flake.lock`.
2. If you load it from a remote repository, push the commit.
3. In the configuration that imports it, update the shared input, apply and commit `flake.lock`.

If Workbench follows the shared input, as in `workbench.follows = "personal/workbench"`, the last
step also updates Workbench.

## Programs with their own updates

Some programs do not come from Nix, so `flake.lock` does not pin them:

- [Neovim plugins and parsers](configuration.md#terminal-tools)
- [Coding agents](configuration.md#coding-agents)
- System packages from APT and Snap, which you update with the tools of Ubuntu

## Undo an update

- **Apply stopped with an error:** fix the cause and run it again. It continues safely after an
  interrupted run.
- **The new version causes problems:** revert the commit that changed `flake.lock` and apply again.

Reverting restores programs and settings. It does not undo changes to application data or to
programs with their own updates. Use a [backup](backups.md) for data.
