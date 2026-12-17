{ pkgs, ... }:
{
  packages = [ pkgs.fd ];

  # Optional Bitwarden Secrets Manager (BWS) setup
  # 1. Create a separate secret for each GitHub token or NetBird setup key. Give a machine
  #    account read access to the secrets you use.
  # 2. Run `nix run .#secret -- --provision` and paste the machine account access token at
  #    the hidden prompt. This requires an unlocked Secret Service keyring.
  #    Alternatively, export BWS_ACCESS_TOKEN in your shell. It takes priority over the keyring.
  # 3. Uncomment either or both settings and replace each UUID with the corresponding BWS
  #    secret ID. Never put token or key values in this file. Run `nix run .#install`.

  # github.tokenId = "11111111-1111-1111-1111-111111111111";
  # netbird.setupKeyId = "22222222-2222-2222-2222-222222222222";

  # GitHub CLI reads the secret on demand unless GH_TOKEN or GITHUB_TOKEN is set.
  # NetBird uses its setup key during install. Without IDs, sign in after installation
  # with `gh auth login` and `sudo netbird up`.
}
