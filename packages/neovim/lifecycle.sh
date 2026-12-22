# shellcheck shell=bash
: "${XDG_DATA_HOME:?}" "${WORKBENCH_RECORDS:?}"

unset NVIM_APPNAME VIMINIT
export LC_ALL=C.UTF-8

site="$XDG_DATA_HOME/nvim/site"
unfinished="$WORKBENCH_RECORDS/unfinished"

list_downloads() (
    shopt -s nullglob
    printf '%s\n' "$site"/{pack/core/opt,parser,parser-info,queries}/* | sort
)

# Neovim mistakes interrupted downloads for complete ones. Until a setup succeeds, keep a list
# of what it started with and remove everything else before the next attempt.
prepare_downloads() {
    local -a partial=()

    if [[ ! -f $unfinished ]]; then
        list_downloads >"$unfinished.pending" || fail 'Cannot list the Neovim plugins.'
        mv "$unfinished.pending" "$unfinished" || fail "Cannot write $unfinished."
        return
    fi

    mapfile -t partial < <(list_downloads | comm -13 "$unfinished" -)
    ((${#partial[@]} == 0)) || rm --recursive --force -- "${partial[@]}" \
        || fail 'Cannot remove interrupted Neovim downloads.'
}

install() {
    local status

    prepare_downloads
    WORKBENCH_SYNC=1 nvim --headless '+if !empty(v:errmsg) | cquit 1 | endif' +qa
    status=$?
    # Headless Neovim omits the final newline.
    echo
    ((status == 0)) || fail 'Neovim setup failed. Check the messages above.'
    rm "$unfinished" || fail "Cannot remove $unfinished."
}
