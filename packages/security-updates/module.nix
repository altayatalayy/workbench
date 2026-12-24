{
  config,
  lib,
  platforms,
  ...
}:
{
  config = lib.mkIf config.programs.security-updates.enable {
    supportedPlatforms.security-updates = platforms.ubuntu;
    systemPackages = [ "unattended-upgrades" ];
    systemd.system.units = [
      "apt-daily.timer"
      "apt-daily-upgrade.timer"
      "unattended-upgrades.service"
    ];

    systemFiles."apt/apt.conf.d/90workbench".source = ./90workbench;
  };
}
