{
  lib,
  config,
  platforms,
  ...
}:
{
  config = lib.mkIf config.programs.docker.enable {
    supportedPlatforms.docker = platforms.ubuntu;
    groups = [ "docker" ];
    systemd.system.units = [
      "containerd.service"
      "docker.service"
    ];

    ubuntu.apt = {
      packages = [
        "docker-ce"
        "docker-ce-cli"
        "containerd.io"
        "docker-buildx-plugin"
        "docker-compose-plugin"
      ];
      repositories.docker = {
        source = ./docker.sources;
        key.url = "https://download.docker.com/linux/ubuntu/gpg";
        key.hash = "sha256-FQDB9W+p4mubj0JFKlU2dXlq3ggHzc4Rl165gXCzpXA=";
      };
    };
  };
}
