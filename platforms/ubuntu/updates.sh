# shellcheck shell=bash
check_updates_config() {
    local config=/etc/apt/apt.conf.d/90workbench

    [[ ! -L $config ]] || fail "Refusing to write through symlink $config."
    if [[ -e $config ]] && ! grep --quiet --line-regexp "// Managed by workbench" "$config"; then
        fail "Review the existing APT file before replacing $config."
    fi
}

configure_updates() {
    local policy="${release:?}/90workbench"
    local config=/etc/apt/apt.conf.d/90workbench
    local origins='Unattended-Upgrade::(Allowed-Origins|Origins-Pattern).*security'
    local settings

    settings=$(apt-config dump) || fail 'Cannot read the APT settings.'
    grep --quiet --extended-regexp "$origins" <<<"$settings" \
        || fail 'Enable Ubuntu security origins in the unattended-upgrades configuration.'

    if ! cmp --silent "$policy" "$config"; then
        sudo install --mode=0644 "$policy" "$config" || fail "Cannot install $config."
    fi

    sudo systemctl enable --now \
        apt-daily.timer apt-daily-upgrade.timer unattended-upgrades.service \
        || fail 'Check the APT timers and unattended-upgrades.service with systemctl status.'
}
