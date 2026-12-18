{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.programs.docker.enable {
    supportedPlatforms.docker = [ "ubuntu-26.04" ];
    groups = [ "docker" ];
    systemd.system.units = [
      "containerd.service"
      "docker.service"
    ];

    apt.conflicts = [
      "docker.io"
      "docker-compose"
      "docker-compose-v2"
      "docker-doc"
      "docker-buildx"
      "podman-docker"
      "containerd"
      "runc"
    ];
    apt.packages = [
      "docker-ce"
      "docker-ce-cli"
      "containerd.io"
      "docker-buildx-plugin"
      "docker-compose-plugin"
    ];

    apt.repositories.docker.source = ./docker.sources;
    apt.repositories.docker.key = pkgs.fetchurl {
      url = "https://download.docker.com/linux/ubuntu/gpg";
      sha256 = "1500c1f56fa9e26b9b8f42452a553675796ade0807cdce11975eb98170b3a570";
    };
  };
}
