# Modules and authentication

`workbench.lib.mkWorkbench { modules = [ ... ]; }` evaluates Nix modules with `lib.evalModules`.
Use `workbench.profiles`, individual `workbench.modules`, local files or inline modules.
Modules receive `config`, `lib` and `pkgs`. See [options](lib/options.nix) and
[profile definitions](profiles/default.nix).

## Ubuntu setup

The shell module provides curl, xz, OpenSSH, GnuPG and terminal definitions through Nix.
Use `ubuntu.packages` for dependencies that need system integration. Docker and NetBird pin
their repository keys in their own modules.

[Ubuntu setup](platforms/ubuntu/) checks for conflicts, installs missing packages together
and enables services. Keep release-specific files in [26.04](platforms/ubuntu/26.04/),
including the APT sources and the `90workbench` security update policy.

## Optional authentication

The infrastructure profile works without a BWS token. Use `gh auth login` and `sudo netbird up`
for interactive sign-in. To use [Bitwarden Secrets Manager][bws]
instead, give a machine account read access to the required secrets.

1. Run `nix run .#secret -- --provision` in a terminal with an unlocked Secret Service keyring.
   The prompt hides input. For a temporary session, supply `BWS_ACCESS_TOKEN` through the
   environment instead. It takes precedence over the keyring.
2. Add the desired secret IDs to `user.nix` and run `nix run .#install`. Use only IDs in Nix.
   The Nix store and Git history can expose literal credentials.

```nix
{
  github.tokenId = "11111111-1111-1111-1111-111111111111";
  netbird.setupKeyId = "22222222-2222-2222-2222-222222222222";
}
```

Each setting is independent and defaults to `null`. Enable the corresponding program and
`programs.secrets`. GitHub CLI fetches its token on demand unless `GH_TOKEN` or `GITHUB_TOKEN`
is set. NetBird reads its setup key from standard input during install. Updates and removal
leave host enrollment intact.

`workbench-secret SECRET_ID` writes the value to standard output. Pass it directly to the
consumer. To remove the stored machine token, run `secret-tool clear service workbench-bws`.

## Custom hooks

Define hooks alongside packages and dotfiles in a module. This example requires the secrets
module and the developer profile's tmux hook.

```nix
{ pkgs, ... }:
{
  hooks.client = {
    script = ./client.sh;
    after = [ "tmux" ];
    runtimeInputs = [ pkgs.curl ];
    secrets.CLIENT_TOKEN = "33333333-3333-3333-3333-333333333333";
  };
}
```

Define `install()` in the Bash file. Add `update()` and `clean()` as needed. Functions must be
safe to repeat. Use `fail 'message'` for errors and `WORKBENCH_RECORDS` to track ownership.
`WORKBENCH` points to the user profile. Use `runtimeEnv` for nonsecret strings.

Workbench validates dependencies and rejects cycles. It activates packages and links before
running hooks in dependency order. Only install and update functions receive declared secrets.
Removal runs clean functions in reverse order using the previous generation. A failure stops
the lifecycle. Fix the reported problem and rerun the command.

[bws]: https://bitwarden.com/help/secrets-manager-cli/
