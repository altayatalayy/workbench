{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.programs.docker.enable {
    ubuntu.packages = [
      "docker-ce"
      "docker-ce-cli"
      "containerd.io"
      "docker-buildx-plugin"
      "docker-compose-plugin"
    ];

    ubuntu.dockerKey = pkgs.fetchurl {
      url = "https://download.docker.com/linux/ubuntu/gpg";
      sha256 = "1500c1f56fa9e26b9b8f42452a553675796ade0807cdce11975eb98170b3a570";
    };
  };
}
