# shellcheck shell=bash
install_snaps() {
    require_tools snap

    local package
    for package in "$@"; do
        snap list "$package" >/dev/null 2>&1 && continue
        snap list >/dev/null || fail 'Cannot query installed snaps. Check snapd.'
        sudo snap install "$package" || fail "Cannot install the $package snap."
    done
}
