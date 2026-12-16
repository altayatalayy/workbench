# shellcheck shell=bash
: "${XDG_CACHE_HOME:?}" "${XDG_DATA_HOME:?}" "${WORKBENCH_RECORDS:?}"

unset NVIM_APPNAME VIMINIT
export LC_ALL=C.UTF-8

data="$XDG_DATA_HOME/nvim"
bytecode="$XDG_CACHE_HOME/nvim/luac"
mason="$data/mason"
existing="$WORKBENCH_RECORDS/existing"
installed="$WORKBENCH_RECORDS/installed"
managed="$WORKBENCH_RECORDS/managed"
tools="$WORKBENCH_RECORDS/mason-tools"

list_installed() (
    shopt -s nullglob dotglob
    entries=("$data"/site/{pack/core/opt,parser,parser-info,queries}/* "$mason"/packages/*)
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

sync_mason() {
    local record='vim.fn.writefile(require("plugins.mason"), vim.env.MASON_TOOLS, "a")'

    MASON_TOOLS="$tools" run_nvim "+lua $record" "+$1" \
        || fail "Neovim setup failed. Check :MasonLog and retry :$1."
}

install() {
    record_existing
    WORKBENCH_SYNC=install sync_mason MasonToolsInstallSync
}

update() {
    record_existing
    WORKBENCH_SYNC=update run_nvim '+lua vim.pack.update(nil, {force=true})' \
        || fail 'Neovim plugin update failed. Check the vim.pack messages.'
    WORKBENCH_SYNC=update sync_mason MasonToolsUpdateSync
}

clean() {
    local path paths declared

    [[ -e $existing ]] || return 0
    list_installed >"$installed" || fail 'Cannot list the installed Neovim plugins.'
    comm --zero-terminated -23 "$installed" "$existing" >"$managed" \
        || fail 'Cannot compare the Neovim plugins.'
    mapfile -d '' -t paths <"$managed" || fail "Cannot read $managed."

    if [[ -e $tools ]]; then
        declared=$(<"$tools") || fail "Cannot read $tools."
    fi

    for path in "${paths[@]}"; do
        # Keep tools that the user installed on demand with :Mason.
        if [[ $path == "$mason"/* && $'\n'$declared$'\n' != *$'\n'"${path##*/}"$'\n'* ]]; then
            continue
        fi
        rm --recursive --force -- "$path" || fail "Cannot remove $path."
    done

    rm --recursive --force -- "$bytecode" || fail "Cannot remove $bytecode."

    if [[ -d $data/site ]]; then
        find "$data/site" -type d -empty -delete || fail "Cannot clean $data/site."
    fi
    if [[ -d $mason ]]; then
        find "$mason" -xtype l -delete || fail "Cannot clean $mason."
        # Without packages, only registry caches remain.
        rmdir "$mason/packages" 2>/dev/null
        [[ -d $mason/packages ]] || rm --recursive --force -- "$mason" \
            || fail "Cannot remove $mason."
    fi
}
