{
  config,
  lib,
  platforms,
  ...
}:
{
  config = lib.mkIf config.programs.security-updates.enable {
    supportedPlatforms.security-updates = platforms.ubuntu;
    ubuntu.apt.packages = [ "unattended-upgrades" ];
    systemd.system.units = [
      "apt-daily.timer"
      "apt-daily-upgrade.timer"
      "unattended-upgrades.service"
    ];

    systemFiles."apt/apt.conf.d/90workbench".source = ./90workbench;

    healthchecks.security-updates.script = ''
      settings=$(apt-config dump)
      origins='Unattended-Upgrade::(Allowed-Origins|Origins-Pattern).*security'
      grep --quiet --extended-regexp "$origins" <<<"$settings" \
          || fail 'Enable Ubuntu security origins in the unattended-upgrades configuration.'
      grep --quiet --line-regexp 'APT::Periodic::Unattended-Upgrade "1";' <<<"$settings" \
          || fail 'Another APT setting turns unattended upgrades off.'
    '';
  };
}
