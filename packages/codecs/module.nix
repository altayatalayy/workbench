{
  config,
  lib,
  platforms,
  ...
}:
{
  config = lib.mkIf config.programs.codecs.enable {
    supportedPlatforms.codecs = platforms.ubuntu;

    # ubuntu-restricted-extras only recommends its codecs, and Workbench skips recommendations.
    ubuntu.apt.packages = [
      "gstreamer1.0-libav"
      "gstreamer1.0-plugins-ugly"
    ];
  };
}
