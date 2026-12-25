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
      directories = [ "projects/work" ];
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

Use `WORKBENCH_PROFILE=""` to bypass all Workbench CLI profiles for a command. This also skips
keyring and network lookups. For example, use it for native login or help.

```bash
WORKBENCH_PROFILE="" gh auth login
WORKBENCH_PROFILE="" bws --help
WORKBENCH_GITHUB_PROFILE=work gh repo list
```

Otherwise, GitHub CLI and BWS CLI select one profile per command, including help and login.

1. A nonempty `WORKBENCH_GITHUB_PROFILE` or `WORKBENCH_BWS_PROFILE` selects a profile by name.
   An unknown name stops the command.
2. The deepest matching directory wins. Use physical paths relative to home. Workbench does
   not create these directories. The older spelling `activation.directories` still works.
3. The `default` profile applies. Without one, the command runs without a profile.

Profiles never inherit values from a parent directory. Use an empty profile with only
`directories` to exclude a subtree.

If **any** variable in the selected profile is already set, even to an empty string, Workbench
skips the entire profile. Names must match exactly. For example, `GH_TOKEN=""` skips a profile
that defines `GH_TOKEN`, while `GITHUB_TOKEN` alone does not.

If a lookup fails, Workbench warns on stderr and runs the command without any profile values.
The tool may use another saved account. Backups, restores, provisioning and installation hooks
still require their configured secrets, even when you bypass CLI profiles.

## Other services

- **GitHub Enterprise:** set `environment.GH_HOST` and `secrets.GH_ENTERPRISE_TOKEN`.
- **NetBird:** set `programs.netbird.enable = true;` and
  `programs.netbird.profiles.default.secrets.NETBIRD_SETUP_KEY`. Without a setup key, run
  `sudo netbird up` after you apply.
- **Backups:** the [backup password](backups.md#settings) is a secret too.
