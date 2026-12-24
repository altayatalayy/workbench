# shellcheck shell=bash
: "${WORKBENCH_RECORDS:?}" "${RECALL_SETTINGS:?}" "${RECALL_HOTKEY:?}"

install_hotkey() {
    local hotkey="$WORKBENCH_RECORDS/recall-hotkey" staged="$WORKBENCH_RECORDS/staged"
    local setcap
    setcap=$(command -v setcap) || fail 'Cannot find setcap.'

    if cmp --silent "$RECALL_HOTKEY" "$hotkey" \
        && "$setcap" -v cap_sys_ptrace+ep "$hotkey" >/dev/null; then
        return 0
    fi

    # File capabilities belong on a private copy outside the Nix store.
    command install --mode=0700 "$RECALL_HOTKEY" "$staged" || fail 'Cannot stage the Recall hotkey.'
    sudo "$setcap" cap_sys_ptrace+ep "$staged" || fail 'Cannot grant Recall terminal access.'
    "$setcap" -v cap_sys_ptrace+ep "$staged" || fail 'Missing Recall hotkey capability.'
    mv --force --no-target-directory "$staged" "$hotkey" || fail 'Cannot install the Recall hotkey.'
}

install() {
    require_tools gjs
    install_hotkey
    gjs "$RECALL_SETTINGS" install "$WORKBENCH_RECORDS/extension" \
        || fail 'Cannot enable Recall Focus.'
}

clean() {
    gjs "$RECALL_SETTINGS" uninstall "$WORKBENCH_RECORDS/extension" \
        || fail 'Cannot remove Recall Focus settings.'
}
