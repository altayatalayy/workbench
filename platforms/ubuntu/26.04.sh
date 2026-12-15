# shellcheck shell=bash
bootstrap_packages=(ca-certificates curl xz-utils)

prepare_bootstrap() {
    require_tools mktemp sha256sum mkdir
    install_missing "${bootstrap_packages[@]}"
}

configure_host() {
    install_missing "${bootstrap_packages[@]}" fontconfig ncurses-term openssh-client gnupg \
        libsecret-tools unattended-upgrades
    configure_updates
}

configure_updates() {
    local config=/etc/apt/apt.conf.d/90workbench
    local origins='Unattended-Upgrade::(Allowed-Origins|Origins-Pattern).*security'
    local settings

    require_tools sudo systemctl apt-config grep
    settings=$(apt-config dump) || fail 'Cannot read the APT settings.'
    grep --quiet --extended-regexp "$origins" <<<"$settings" \
        || fail 'Enable Ubuntu security origins in the unattended-upgrades configuration.'

    [[ ! -L $config ]] || fail "Refusing to write through symlink $config."
    if [[ -e $config ]] && ! grep --quiet --line-regexp "// Managed by workbench" "$config"; then
        fail "Review the existing APT file before replacing $config."
    fi
    if ! sudo tee "$config" >/dev/null <<'APT'
// Managed by workbench
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
Unattended-Upgrade::Automatic-Reboot "false";
APT
    then
        fail "Cannot write $config."
    fi

    sudo systemctl enable --now \
        apt-daily.timer apt-daily-upgrade.timer unattended-upgrades.service \
        || fail 'Check the APT timers and unattended-upgrades.service with systemctl status.'
}
