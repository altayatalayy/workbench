# shellcheck shell=bash
bootstrap_packages=(ca-certificates curl xz-utils)

prepare_bootstrap() {
    install_missing "${bootstrap_packages[@]}"
    require_tools curl xz
}

configure_host() {
    require_tools sudo systemctl apt-config grep tee dpkg-query cmp install id
    configure_docker_repo
    install_missing "${bootstrap_packages[@]}" ncurses-term openssh-client gnupg \
        gjs unattended-upgrades \
        docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

    sudo systemctl enable --now containerd.service docker.service \
        || fail 'Check containerd.service and docker.service with systemctl status.'
    configure_docker_access
    configure_updates
}

# The docker-ce package creates the docker group.
configure_docker_access() {
    local user groups

    user=$(id --user --name) || fail 'Cannot determine the current user.'
    # Query by name to include membership that this login session does not have yet.
    groups=$(id --groups --name "$user") || fail "Cannot read the groups of $user."
    [[ " $groups " != *' docker '* ]] || return 0

    sudo usermod --append --groups docker "$user" || fail "Cannot add $user to the docker group."
}

configure_updates() {
    local config=/etc/apt/apt.conf.d/90workbench
    local origins='Unattended-Upgrade::(Allowed-Origins|Origins-Pattern).*security'
    local settings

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

configure_docker_repo() {
    local package conflicts=()
    local key=/etc/apt/keyrings/docker.asc
    local source=/etc/apt/sources.list.d/docker.sources
    local repo="${platforms:?}/ubuntu/docker.sources"

    for package in docker.io docker-compose docker-compose-v2 docker-doc docker-buildx \
        podman-docker containerd runc; do
        if package_installed "$package"; then
            conflicts+=("$package")
        fi
    done
    if ((${#conflicts[@]})); then
        fail "Review and remove packages that conflict with Docker Engine: ${conflicts[*]}"
    fi

    if [[ -e /etc/apt/sources.list.d/docker.list ]]; then
        fail 'Migrate /etc/apt/sources.list.d/docker.list to docker.sources before installing.'
    fi
    if [[ -L $source ]] || { [[ -e $source ]] && ! cmp --silent "$repo" "$source"; }; then
        fail "Review $source before installing Docker Engine."
    fi

    local signing_key=${docker_key:?}
    if [[ -L $key ]] || { [[ -e $key ]] && ! cmp --silent "$signing_key" "$key"; }; then
        fail "Review the Docker signing key at $key."
    fi

    install_missing ca-certificates
    if [[ ! -e $key ]]; then
        sudo install -D --mode=0644 "$signing_key" "$key" || fail "Cannot install $key."
    fi
    if [[ ! -e $source ]]; then
        sudo install --mode=0644 "$repo" "$source" || fail "Cannot install $source."
    fi
}
