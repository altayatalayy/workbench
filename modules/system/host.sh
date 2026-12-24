# shellcheck shell=bash
check_platform() {
    # shellcheck disable=SC1091
    source /etc/os-release || fail 'Cannot read /etc/os-release.'
    local architecture
    architecture=$(uname --machine) || fail 'Cannot determine the host architecture.'
    [[ $ID-$VERSION_ID == "$1" && $architecture == "$2" ]] \
        || fail "Expected $1 on $2. Found $PRETTY_NAME on $architecture."
}

join_groups() {
    local user memberships group
    user=$(id --user --name) || fail 'Cannot determine the current user.'
    # A login session can lag behind the group database.
    memberships=$(id --groups --name "$user") || fail "Cannot read the groups of $user."
    for group in "$@"; do
        [[ " $memberships " != *" $group "* ]] || continue
        sudo usermod --append --groups "$group" "$user" || fail "Cannot join $group."
    done
}
