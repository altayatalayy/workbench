# shellcheck shell=bash
install() {
    local enrolled="${WORKBENCH_RECORDS:?}/enrolled"
    [[ ! -f $enrolled ]] || return 0

    require_tools sudo netbird
    load_secrets
    export -n NETBIRD_SETUP_KEY
    printf '%s' "${NETBIRD_SETUP_KEY:?}" | sudo netbird up --setup-key-file /dev/stdin \
        || fail 'Cannot connect NetBird. Check the service and setup key.'
    touch "$enrolled" || fail 'Cannot record NetBird enrollment.'
}
