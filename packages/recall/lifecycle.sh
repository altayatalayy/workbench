# shellcheck shell=bash
: "${XDG_STATE_HOME:?}" "${WORKBENCH_RECORDS:?}"

managed="$WORKBENCH_RECORDS/managed"

install() {
    if [[ ! -e $managed && -L $XDG_STATE_HOME/recall/profile ]]; then
        echo 'Keeping the existing Recall installation.'
        return 0
    fi

    # Record ownership first so that clean() covers an interrupted installation.
    touch "$managed" || fail "Cannot write $managed."
    recall-install || fail 'Cannot install Recall.'
}

update() {
    install
}

clean() {
    [[ -e $managed ]] || return 0
    recall-uninstall || fail 'Cannot uninstall Recall.'
}
