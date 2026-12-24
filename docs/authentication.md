# Authentication

A profile gives a program plain `environment` values and `secrets`. Each secret names the provider
that stores it, so no token enters your configuration. See the
[full template](../templates/full/user.nix) for a complete example.

| Provider | Stores the value in |
| --- | --- |
| `keyring` | The Secret Service keyring of your desktop |
| `bws` | Bitwarden Secrets Manager, identified by the UUID of the secret |

```nix
{ config, ... }:
{
  programs.bws.profiles.work.secrets.BWS_ACCESS_TOKEN.keyring.name = "bws-work";

  programs.github.profiles = {
    default.secrets.GH_TOKEN.keyring.name = "github-personal";
    work = {
      activation.directories = [ "projects/work" ];
      secrets.GH_TOKEN.bws = {
        profile = config.programs.bws.profiles.work.ref;
        id = "11111111-1111-1111-1111-111111111111";
      };
    };
  };
}
```

## Store secrets

Unlock the keyring before you apply. Apply asks for missing keyring values at a hidden prompt.
Before it stores a Bitwarden token, it checks that the token can read the secrets that need it.

To replace a value, run this command with its name. Uninstall keeps all stored values.

```bash
nix run .#secret -- provision keyring/bws-work
```

## Select a profile

GitHub CLI and BWS CLI use one profile per command. The first rule that matches applies:

1. Help, version and native login, such as `gh auth login`, run without a profile.
   `gh auth git-credential` still uses one.
2. `WORKBENCH_GITHUB_PROFILE` or `WORKBENCH_BWS_PROFILE` selects a profile by name.
3. If a credential such as `GH_TOKEN` or `BWS_ACCESS_TOKEN` is already set, the command uses it.
4. The profile with the deepest activation directory that contains the current directory applies.
5. The `default` profile applies. Without one, the command runs without a profile.

If Workbench cannot read a secret, the command does not run.

## Other services

- **GitHub Enterprise:** set `environment.GH_HOST` and `secrets.GH_ENTERPRISE_TOKEN`.
- **NetBird:** set `programs.netbird.enable = true;` and
  `programs.netbird.profiles.default.secrets.NETBIRD_SETUP_KEY`. Without a setup key, run
  `sudo netbird up` after you apply.
- **Backups:** the [backup password](backups.md#settings) is a secret too.
