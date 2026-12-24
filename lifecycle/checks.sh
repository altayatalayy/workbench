# shellcheck shell=bash
check_platform() {
    # shellcheck disable=SC1091
    source /etc/os-release || fail 'Cannot read /etc/os-release.'
    local architecture
    architecture=$(uname --machine) || fail 'Cannot determine the host architecture.'
    [[ $ID-$VERSION_ID == "$1" && $architecture == "$2" ]] \
        || fail "Expected $1 on $2. Found $PRETTY_NAME on $architecture."
}
