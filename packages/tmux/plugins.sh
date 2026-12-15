# shellcheck shell=bash
sync_tmux() (
    : "${action:?}" "${tmp:?}"

    local tpm="$HOME/.local/share/tmux/plugins/tpm"

    if [[ ! -e $tpm ]]; then
        git clone https://github.com/tmux-plugins/tpm "$tpm" \
            || fail "Cannot download TPM to $tpm."
    fi

    # Isolate plugin setup from the user's running tmux server.
    unset TMUX
    export TMUX_TMPDIR="$tmp"
    tmux -f "$HOME/.config/tmux/tmux.conf" new-session -d -s workbench 'sleep infinity' \
        || fail 'Cannot start a temporary tmux server.'
    trap 'tmux kill-server || fail "Cannot stop the temporary tmux server."' EXIT

    "$tpm/bin/install_plugins" || fail 'TPM could not install tmux plugins.'
    if [[ $action == update ]]; then
        "$tpm/bin/update_plugins" all || fail 'TPM could not update tmux plugins.'
    fi
)
