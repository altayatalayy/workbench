# shellcheck shell=bash
backup_target() {
    local relative=$1 source=$2
    local target="$HOME/$1" saved="$state/backup/$1"

    if [[ -L $target && $target -ef $source ]]; then
        return
    fi
    if [[ ! -e $target && ! -L $target ]]; then
        return
    fi
    if [[ -e $saved || -L $saved || -e $state/installed ]]; then
        fail "Conflict at $target. Move the conflicting file and retry."
    fi

    mkdir --parents "${saved%/*}" || fail "Cannot create the backup directory for $target."
    printf '%s\n' "$relative" >>"$state/backups" || fail "Cannot record the backup for $target."
    mv --no-target-directory "$target" "$saved" || fail "Cannot back up $target to $saved."
}

# The checkout may no longer contain a file or even its package.
remove_links() {
    local mode=$1 record source target link
    for record in "$state"/stow-*; do
        [[ -f $record ]] || continue
        while IFS= read -r -d '' source; do
            [[ $mode == stale && -e $source ]] && continue
            target="$HOME/${source#"$repo"/packages/*/dotfiles/}"
            [[ -L $target ]] || continue
            link=$(readlink "$target") || fail "Cannot read $target."
            [[ $link == /* ]] || link="${target%/*}/$link"
            link=$(realpath --canonicalize-missing --no-symlinks "$link") \
                || fail "Cannot resolve $target."
            if [[ $link == "$source" ]]; then
                unlink "$target" || fail "Cannot remove $target."
            fi
        done <"$record" || fail "Cannot read $record."
        if [[ $mode == all || ! -d $repo/packages/${record##*/stow-}/dotfiles ]]; then
            rm "$record" || fail "Cannot clear $record."
        fi
    done
}

link_configs() {
    local package source relative name
    local stow_options
    remove_links stale
    mkdir --parents "$HOME/.config" || fail "Cannot create $HOME/.config."

    # Check directories before files so we never move files out of an old linked checkout.
    for package in "$repo"/packages/*/dotfiles; do
        name=${package%/*}
        name=${name##*/}
        stow_options=(--dir="${package%/*}" --target="$HOME")
        if [[ -d $package/.config/nvim ]]; then
            # vim.pack may replace the lockfile. Link the complete Neovim directory.
            backup_target .config/nvim "$package/.config/nvim"
            printf '%s\0' "$package/.config/nvim" >"$state/stow-$name" \
                || fail "Cannot record ownership of $package."
        else
            stow_options+=(--no-folding)
            find "$package" -mindepth 1 -print0 >"$tmp/paths" \
                || fail "Cannot list files in $package."
            while IFS= read -r -d '' source; do
                relative=${source#"$package"/}
                [[ $relative == .config ]] && continue
                if [[ -d $source && -d $HOME/$relative && ! -L $HOME/$relative ]]; then
                    continue
                fi
                backup_target "$relative" "$source"
            done <"$tmp/paths"
            find "$package" -type f -print0 >"$state/stow-$name" \
                || fail "Cannot record ownership of $package."
        fi
        stow "${stow_options[@]}" dotfiles || fail "Cannot link $package."
    done
}

unlink_configs() {
    local relative target saved
    remove_links all

    [[ -f $state/backups ]] || return 0
    while IFS= read -r relative; do
        target="$HOME/$relative"
        saved="$state/backup/$relative"
        [[ -e $saved || -L $saved ]] || continue

        if [[ -d $target && ! -L $target ]]; then
            find "$target" -depth -type d -empty -delete \
                || fail "Cannot remove empty directories under $target."
        fi
        if [[ -e $target || -L $target ]]; then
            fail "Cannot restore $saved. Move $target and retry uninstall."
        fi
        mkdir --parents "${target%/*}" || fail "Cannot create the directory for $target."
        mv --no-target-directory "$saved" "$target" || fail "Cannot restore $saved."
    done <"$state/backups" || fail "Cannot read $state/backups."
    rm "$state/backups" || fail 'Cannot clear the backup list.'
}
