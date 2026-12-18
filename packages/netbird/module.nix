{
  secrets,
  config,
  lib,
  platforms,
  ...
}:
{
  options.programs.netbird.secrets.default = lib.mkOption {
    type = lib.types.nullOr secrets.reference;
    default = null;
  };

  config = lib.mkMerge [
    {
      errors = lib.optional (
        config.programs.netbird.secrets.default != null && !config.programs.netbird.enable
      ) "Enable programs.netbird.enable for NetBird authentication.";
    }
    (lib.mkIf config.programs.netbird.enable {
      supportedPlatforms.netbird = platforms.ubuntu;
      systemd.system.units = [ "netbird.service" ];
      systemPackages = [ "netbird" ];
      apt.repositories.netbird.source = ./netbird.sources;
      apt.repositories.netbird.key = {
        url = "https://pkgs.netbird.io/debian/public.key";
        hash = "sha256-a9Q0wH58OnEhHeecoofpO0Xere3Et08aLoPhGr5uC/U=";
      };

      hooks.netbird = lib.mkIf (config.programs.netbird.secrets.default != null) {
        script = ./lifecycle.sh;
        secrets.NETBIRD_SETUP_KEY = config.programs.netbird.secrets.default;
      };
    })
  ];
}
