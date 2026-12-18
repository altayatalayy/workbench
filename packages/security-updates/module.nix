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

    preflight = ''
      require_tools apt-config
      policy=/etc/apt/apt.conf.d/90workbench
      if [[ -L $policy ]] || { [[ -e $policy ]] &&
          ! grep --quiet --line-regexp '// Managed by workbench' "$policy"; }; then
          fail "Review the existing APT file before replacing $policy."
      fi
    '';

    apt.afterInstall = ''
      settings=$(apt-config dump) || fail 'Cannot read the APT settings.'
      origins='Unattended-Upgrade::(Allowed-Origins|Origins-Pattern).*security'
      grep --quiet --extended-regexp "$origins" <<<"$settings" \
          || fail 'Enable Ubuntu security origins in the unattended-upgrades configuration.'

      if ! cmp --silent ${./90workbench} "$policy"; then
          sudo install --mode=0644 ${./90workbench} "$policy" || fail "Cannot install $policy."
      fi
    '';
  };
}
