# shellcheck shell=bash
sync_editor() {
    : "${action:?}"

    local mason=MasonToolsInstallSync
    local check_errors='+if !empty(v:errmsg) | cquit 1 | endif'

    if [[ $action == update ]]; then
        WORKBENCH_SYNC=update timeout 15m nvim --headless \
            '+lua vim.pack.update(nil, {force=true})' "$check_errors" +qa \
            || fail 'Neovim plugin update failed. Check the vim.pack messages.'
        mason=MasonToolsUpdateSync
    fi

    WORKBENCH_SYNC="$action" timeout 15m nvim --headless "+$mason" "$check_errors" +qa \
        || fail "Neovim setup failed. Check :MasonLog and retry :$mason."
}
