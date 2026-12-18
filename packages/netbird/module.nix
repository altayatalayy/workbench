{
  secrets,
  config,
  lib,
  pkgs,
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
      supportedPlatforms.netbird = [ "ubuntu-26.04" ];
      systemd.system.units = [ "netbird.service" ];
      apt.packages = [ "netbird" ];
      apt.repositories.netbird.source = ./netbird.sources;
      apt.repositories.netbird.key = pkgs.fetchurl {
        url = "https://pkgs.netbird.io/debian/public.key";
        sha256 = "6bd434c07e7c3a71211de79ca287e93b45deadedc4b74f1a2e83e11abe6e0bf5";
      };

      hooks.netbird = lib.mkIf (config.programs.netbird.secrets.default != null) {
        script = ./lifecycle.sh;
        secrets.NETBIRD_SETUP_KEY = config.programs.netbird.secrets.default;
      };
    })
  ];
}
