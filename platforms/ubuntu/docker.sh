# shellcheck shell=bash
check_docker() {
    local package conflicts=()
    for package in docker.io docker-compose docker-compose-v2 docker-doc docker-buildx \
        podman-docker containerd runc; do
        if package_installed "$package"; then
            conflicts+=("$package")
        fi
    done
    if ((${#conflicts[@]})); then
        fail "Review and remove packages that conflict with Docker Engine: ${conflicts[*]}"
    fi
    check_repo docker "$1"
}

enable_docker() {
    local user groups

    sudo systemctl enable --now containerd.service docker.service \
        || fail 'Check containerd.service and docker.service with systemctl status.'

    user=$(id --user --name) || fail 'Cannot determine the current user.'
    # Query by name to include membership that this login session does not have yet.
    groups=$(id --groups --name "$user") || fail "Cannot read the groups of $user."
    [[ " $groups " != *' docker '* ]] || return 0

    sudo usermod --append --groups docker "$user" || fail "Cannot add $user to the docker group."
}
