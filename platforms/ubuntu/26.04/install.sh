# shellcheck shell=bash
: "${ubuntu:?}"
# shellcheck source=platforms/ubuntu/docker.sh
source "$ubuntu/docker.sh" || fail 'Cannot load Docker setup.'
# shellcheck source=platforms/ubuntu/updates.sh
source "$ubuntu/updates.sh" || fail 'Cannot load security update settings.'

install_ubuntu() {
    local docker_key=$1 netbird_key=$2
    local add_netbird_repo=false
    shift 2

    require_tools sudo systemctl apt-config grep dpkg-query cmp install id
    check_updates_config
    if [[ -n $docker_key ]]; then
        check_docker "$docker_key"
    fi
    if [[ -n $netbird_key ]] && ! package_installed netbird; then
        check_repo netbird "$netbird_key"
        add_netbird_repo=true
    fi

    # APT needs the system trust store before contacting either HTTPS repository.
    install_missing ca-certificates
    if [[ -n $docker_key ]]; then
        install_repo docker "$docker_key"
    fi
    if [[ $add_netbird_repo == true ]]; then
        install_repo netbird "$netbird_key"
    fi

    install_missing unattended-upgrades "$@"
    configure_updates

    if [[ -n $docker_key ]]; then
        enable_docker
    fi
    if [[ -n $netbird_key ]]; then
        sudo systemctl enable --now netbird.service || fail 'Cannot start netbird.service.'
    fi
}
