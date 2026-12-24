{
  config,
  lib,
  platforms,
  secretOptions,
  ...
}:
let
  inherit (config.programs.netbird.profiles.default) environment secrets;
in
{
  options.programs.netbird.profiles = secretOptions.defaultProfile;

  config = lib.mkIf config.programs.netbird.enable {
    supportedPlatforms.netbird = platforms.ubuntu;
    systemd.system.units = [ "netbird.service" ];
    ubuntu.apt = {
      packages = [ "netbird" ];
      repositories.netbird = {
        source = ./netbird.sources;
        key.url = "https://pkgs.netbird.io/debian/public.key";
        key.hash = "sha256-a9Q0wH58OnEhHeecoofpO0Xere3Et08aLoPhGr5uC/U=";
      };
    };

    hooks.netbird = lib.mkIf (secrets != { }) {
      script = ./lifecycle.sh;
      inherit environment secrets;
    };
  };
}
