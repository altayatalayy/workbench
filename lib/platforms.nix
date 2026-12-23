{ lib }:
let
  ubuntu = {
    "20.04" = "focal";
    "22.04" = "jammy";
    "24.04" = "noble";
    "26.04" = "resolute";
  };

  releases = lib.mapAttrs' (
    version: codename:
    lib.nameValuePair "ubuntu-${version}" {
      inherit version codename;
      distribution = "ubuntu";
      packageManager = "apt";
    }
  ) ubuntu;
in
{
  inherit releases;
  default = "ubuntu-26.04";
  ubuntu = builtins.attrNames releases;
  systems.x86_64-linux.debianArchitecture = "amd64";
}
