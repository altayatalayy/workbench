# shellcheck shell=bash
: "${XDG_CONFIG_HOME:?}" "${XDG_DATA_HOME:?}" "${PLUGIN_DIR:?}" "${TPM:?}"

plugins="$XDG_DATA_HOME/$PLUGIN_DIR"

sync_plugins() (
    tmp=$(mktemp --directory) || fail 'Cannot create a tmux socket directory.'
    trap 'rm --recursive --force -- "$tmp"' EXIT

    # Isolate plugin setup from the user's running tmux server.
    unset TMUX
    export TMUX_TMPDIR="$tmp"
    tmux -f "$XDG_CONFIG_HOME/tmux/tmux.conf" new-session -d -s workbench 'sleep infinity' \
        || fail 'Cannot start a temporary tmux server.'
    trap 'tmux kill-server; rm --recursive --force -- "$tmp"' EXIT

    "$TPM/bin/install_plugins" || fail 'TPM could not install tmux plugins.'
    if [[ $1 == update ]]; then
        # TPM updates plugins in background jobs and loses their exit status.
        report=$("$TPM/bin/update_plugins" all 2>&1) || fail "TPM failed: $report"
        echo "$report"
        [[ $report != *'update fail'* ]] || fail 'TPM could not update tmux plugins.'
    fi
)

install() {
    sync_plugins install
}

update() {
    sync_plugins update
}

clean() {
    [[ -d $plugins ]] || return 0
    rm --recursive --force -- "$plugins" || fail "Cannot remove $plugins."
    rmdir --ignore-fail-on-non-empty -- "${plugins%/*}" || fail "Cannot remove ${plugins%/*}."
}
