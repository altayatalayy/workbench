{
  config,
  lib,
  pkgs,
  ...
}:
{
  ubuntu.packages = [ "netbird" ];
  ubuntu.netbirdKey = pkgs.fetchurl {
    url = "https://pkgs.netbird.io/debian/public.key";
    sha256 = "6bd434c07e7c3a71211de79ca287e93b45deadedc4b74f1a2e83e11abe6e0bf5";
  };

  hooks.netbird = lib.mkIf (config.netbird.secrets.default != null) {
    script = ./lifecycle.sh;
    secrets.NETBIRD_SETUP_KEY = config.netbird.secrets.default;
  };
}
