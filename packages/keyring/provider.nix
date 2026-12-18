{ lib, pkgs }:
{
  type = lib.types.strMatching "[a-zA-Z][a-zA-Z0-9_.-]*";
  runtimeInputs = [ pkgs.libsecret ];
  scripts = [ ./keyring.sh ];
  get = name: "read_keyring keyring ${name}";
  provision =
    names:
    lib.genAttrs names (name: {
      check = "lookup_keyring keyring ${name}";
      prompt = "prompt_keyring keyring ${name}";
    });
}
