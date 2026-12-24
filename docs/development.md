# Develop Workbench

| Directory | Content |
| --- | --- |
| `packages/` | Programs that a configuration turns on or off |
| `modules/` | Infrastructure such as dotfiles, hooks, system files and secrets |
| `lib/` | Evaluation, supported platforms and helpers that modules get as `utils` |
| `vm/` | Disposable test VMs |

Modules in `modules/` add their part of an installation through the internal `lifecycle` options.
The [healthchecks module](../modules/healthchecks/default.nix) is a small example.

## Check changes

`nix develop` opens a shell with all tools. Run `pre-commit install` there once per checkout, so
that every commit runs the local checks.

- `nix fmt` formats and lints the sources.
- `nix flake check` runs all local checks. They need no VM.
- `nix run .#test` tests complete installations in VMs. In this checkout it runs the tests of
  Workbench itself instead of a single configuration.

## VM tests

| Command | Coverage |
| --- | --- |
| `nix run .#test` | Standard suite on all releases |
| `nix run .#test -- 24.04` | Standard suite on one release |
| `nix run .#test -- --full` | Full suite on the newest release |
| `nix run .#test -- --full 22.04` | Full suite on one release |
| `nix run .#test -- --full --all` | Full suite on all releases |

Both suites test the lifecycle from bootstrap to uninstall with real sudo, systemd and a GNOME
keyring. This includes conflicts, retries, a reboot and backups.

- The standard suite uses a few small programs and has no external network.
- The full suite adds all profiles. It leaves out Chromium and the coding agents, because they take
  long to download. Recall's own repository tests its desktop behavior.

The tests need x86-64 Linux, read and write access to `/dev/kvm` and 4 GB of memory for each
release. Releases run at the same time. The first run downloads the Ubuntu images into the Nix
store, where they stay until you collect garbage.

Each VM writes a log to `~/.cache/workbench-vm`, or to `workbench-vm` under `$XDG_CACHE_HOME`.
