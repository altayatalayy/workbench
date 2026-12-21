# shellcheck shell=bash
: "${XDG_CACHE_HOME:?}" "${XDG_DATA_HOME:?}" "${WORKBENCH_RECORDS:?}"

unset NVIM_APPNAME VIMINIT
export LC_ALL=C.UTF-8

data="$XDG_DATA_HOME/nvim"
bytecode="$XDG_CACHE_HOME/nvim/luac"
existing="$WORKBENCH_RECORDS/existing"
installed="$WORKBENCH_RECORDS/installed"
managed="$WORKBENCH_RECORDS/managed"

list_installed() (
    shopt -s nullglob dotglob
    entries=("$data"/site/{pack/core/opt,parser,parser-info,queries}/*)
    ((${#entries[@]} == 0)) || printf '%s\0' "${entries[@]}" | sort --zero-terminated
)

# Remember what clean() must keep before Neovim adds anything.
record_existing() {
    [[ ! -e $existing ]] || return 0
    list_installed >"$existing.pending" || fail 'Cannot list the existing Neovim plugins.'
    mv "$existing.pending" "$existing" || fail "Cannot write $existing."
}

run_nvim() {
    local status

    timeout 15m nvim --headless "$@" '+if !empty(v:errmsg) | cquit 1 | endif' +qa
    status=$?
    # Headless Neovim omits the final newline.
    echo
    return "$status"
}

install() {
    record_existing
    WORKBENCH_SYNC=install run_nvim || fail 'Neovim setup failed. Check the messages above.'
}

update() {
    record_existing
    WORKBENCH_SYNC=update run_nvim '+lua vim.pack.update(nil, {force=true})' \
        || fail 'Neovim plugin update failed. Check the vim.pack messages.'
    # Restart so that the updated nvim-treesitter chooses the parser revisions.
    WORKBENCH_SYNC=update run_nvim || fail 'Neovim parser update failed. Check the messages above.'
}

clean() {
    local path paths

    [[ -e $existing ]] || return 0
    list_installed >"$installed" || fail 'Cannot list the installed Neovim plugins.'
    comm --zero-terminated -23 "$installed" "$existing" >"$managed" \
        || fail 'Cannot compare the Neovim plugins.'
    mapfile -d '' -t paths <"$managed" || fail "Cannot read $managed."

    for path in "${paths[@]}"; do
        rm --recursive --force -- "$path" || fail "Cannot remove $path."
    done

    rm --recursive --force -- "$bytecode" || fail "Cannot remove $bytecode."

    if [[ -d $data/site ]]; then
        find "$data/site" -type d -empty -delete || fail "Cannot clean $data/site."
    fi
}
