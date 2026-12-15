# shellcheck shell=bash
: "${state:?}" "${repo:?}"

check_checkout() {
    local list source

    for list in "$state/links" "$state/links.pending"; do
        [[ -s $list ]] || continue
        IFS= read -r -d '' source <"$list" || fail "Cannot read $list."
        [[ ${source%/packages/*} == "$repo" ]] || fail "Run Workbench in ${source%/packages/*}."
    done
}

# A failed restow can leave links from both the previous and pending dotfile lists.
remove_stale_links() {
    local list source target link

    for list in "$state/links" "$state/links.pending"; do
        [[ -f $list ]] || continue
        while IFS= read -r -d '' source; do
            [[ $source == "$repo"/packages/*/dotfiles/* ]] || fail "Invalid path in $list."
            [[ ! -e $source ]] || continue

            target="$HOME/${source#"$repo"/packages/*/dotfiles/}"
            [[ -L $target ]] || continue

            link=$(readlink "$target") || fail "Cannot read $target."
            [[ $link == /* ]] || link="${target%/*}/$link"
            link=$(realpath --canonicalize-missing --no-symlinks "$link") \
                || fail "Cannot resolve $target."

            if [[ $link == "$source" ]]; then
                unlink "$target" || fail "Cannot remove $target."
            fi
        done <"$list" || fail "Cannot read $list."
    done
}

stow_package() {
    local package=$1 mode=$2 nvim="$HOME/.config/nvim"
    local options=("${@:2}")

    if [[ -d $package/.config/nvim ]]; then
        # vim.pack replaces its lockfile, so link the whole directory.
        if [[ $mode != --delete && -d $nvim && ! -L $nvim ]]; then
            fail "Move $nvim before installing."
        fi
    else
        options+=(--no-folding)
    fi

    stow --dir="${package%/*}" --target="$HOME" "${options[@]}" dotfiles \
        || fail "Check conflicts in $package."
}

check_configs() {
    local package report conflicts=0

    for package in "$repo"/packages/*/dotfiles; do
        if ! report=$(stow_package "$package" --restow --simulate 2>&1); then
            printf '%s\n' "$report" >&2
            conflicts=1
        fi
    done

    ((conflicts == 0)) || fail 'Resolve the dotfile conflicts above and retry.'
}

stow_configs() {
    local package

    for package in "$repo"/packages/*/dotfiles; do
        stow_package "$package" "$1"
    done
}

link_configs() {
    mkdir --parents "$HOME/.config" || fail 'Cannot create the configuration directory.'
    remove_stale_links

    find "$repo"/packages/*/dotfiles \( -path '*/.config/nvim' -prune -o -type f \) -print0 \
        >"$1" || fail 'Cannot list dotfiles.'
    mv "$1" "$state/links.pending" || fail 'Cannot record pending dotfiles.'

    stow_configs --restow
    mv "$state/links.pending" "$state/links" || fail 'Cannot save the dotfile list.'
}
