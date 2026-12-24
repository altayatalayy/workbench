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

    systemPackages = [
      "docker-ce"
      "docker-ce-cli"
      "containerd.io"
      "docker-buildx-plugin"
      "docker-compose-plugin"
    ];

    apt.repositories.docker.source = ./docker.sources;
    apt.repositories.docker.key = {
      url = "https://download.docker.com/linux/ubuntu/gpg";
      hash = "sha256-FQDB9W+p4mubj0JFKlU2dXlq3ggHzc4Rl165gXCzpXA=";
    };
  };
}
