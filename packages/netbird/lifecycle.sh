# shellcheck shell=bash
install() {
    require_tools sudo netbird
    export -n NETBIRD_SETUP_KEY
    printf '%s' "${NETBIRD_SETUP_KEY:?}" | sudo netbird up --setup-key-file /dev/stdin \
        || fail 'Cannot connect NetBird. Check the service and setup key.'
}
