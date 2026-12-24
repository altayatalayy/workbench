# shellcheck shell=bash
: "${SUDO_POLICY:?}"

install() {
    echo 'Warning: every process running as your user can use sudo without a password.' >&2
    sudo -- "$SUDO_POLICY" install || fail 'Cannot enable passwordless sudo.'
}

clean() {
    sudo -- "$SUDO_POLICY" remove || fail 'Cannot remove the Workbench sudo policy.'
}
