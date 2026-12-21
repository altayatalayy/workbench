# shellcheck shell=bash
: "${SUDO_POLICY:?}"

install() {
    sudo -- "$SUDO_POLICY" install || fail 'Cannot enable passwordless sudo.'
}

update() { install; }

clean() {
    sudo -- "$SUDO_POLICY" remove || fail 'Cannot remove the Workbench sudo policy.'
}
