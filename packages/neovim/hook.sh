# shellcheck shell=bash
: "${XDG_CACHE_HOME:?}" "${XDG_DATA_HOME:?}" "${WORKBENCH_RECORDS:?}"

unset NVIM_APPNAME VIMINIT
export LC_ALL=C.UTF-8

site="$XDG_DATA_HOME/nvim/site"
# Lists the downloads that an unfinished setup started with.
unfinished="$WORKBENCH_RECORDS/unfinished"

list_downloads() (
    shopt -s nullglob
    printf '%s\n' "$site"/{pack/core/opt,parser,parser-info,queries}/* | sort
)

# Neovim mistakes interrupted downloads for complete ones, so remove what a setup added.
discard_unfinished() {
    local -a partial=()
    [[ -f $unfinished ]] || return 0

    mapfile -t partial < <(list_downloads | comm -13 "$unfinished" -)
    ((${#partial[@]} == 0)) || rm --recursive --force -- "${partial[@]}" \
        || fail 'Cannot remove interrupted Neovim downloads.'
    # Interrupted parser builds leave locks that block the next build.
    rm --recursive --force -- "$XDG_CACHE_HOME/tree-sitter/lock" \
        || fail 'Cannot remove interrupted parser builds.'
    rm "$unfinished" || fail "Cannot remove $unfinished."
}

install() {
    local status

    discard_unfinished
    # Never leave a partial list, because the next run removes everything that is not on it.
    list_downloads >"$unfinished.pending" || fail 'Cannot list the Neovim plugins.'
    mv "$unfinished.pending" "$unfinished" || fail "Cannot write $unfinished."
    # Clean up after errors and Ctrl-C right away, before the user adds other files.
    trap discard_unfinished EXIT

    WORKBENCH_SYNC=1 nvim --headless '+if !empty(v:errmsg) | cquit 1 | endif' +qa
    status=$?
    # Headless Neovim omits the final newline.
    echo
    ((status == 0)) || fail 'Neovim setup failed. Check the messages above.'

    rm "$unfinished" || fail "Cannot remove $unfinished."
}

clean() { discard_unfinished; }
