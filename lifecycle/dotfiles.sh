# shellcheck shell=bash
declare -a directories layers
declare -A overrides
: "${state:?}" "${repo:?}"

stow_dir="$state/stow"
configs=()

read_configs() {
    : "${tmp:?}"
    local path package generated
    local -a sources=("$@" "${layers[@]}")
    overrides=()
    if [[ -e $repo/overrides || -L $repo/overrides ]]; then
        [[ -d $repo/overrides ]] || fail "Expected a directory at $repo/overrides."
        sources+=("$repo/overrides")
    fi

    # Stow recognizes overrides only between packages under the same directory.
    mkdir --parents "$stow_dir" || fail 'Cannot create the Stow directory.'
    # Let a temporary Stow simulation recognize links owned by the active checkout.
    touch "$stow_dir/.stow" || fail "Cannot mark $stow_dir."
    configs=()
    for path in "${sources[@]}"; do
        if [[ -f $path && -x $path ]]; then
            generated="$state/generated/${path##*/}"
            if [[ ! -d $generated ]]; then
                "$path" "$tmp/generated" || fail "Cannot generate dotfiles with $path."
                mkdir --parents "$state/generated" || fail 'Cannot create the generated groups.'
                mv "$tmp/generated" "$generated" || fail "Cannot save $generated."
            fi
            path=$generated
        fi
        [[ -d $path ]] || fail "Missing dotfile directory $path."
        package="$stow_dir/${path##*/}"
        if [[ ! -L $package ]]; then
            ln --symbolic --no-target-directory "$path" "$package" || fail "Cannot register $path."
        elif [[ $(readlink "$package") != "$path" ]]; then
            fail "Unexpected Stow package at $package."
        fi
        if ((${#configs[@]} >= $#)); then
            overrides[$package]=1
        fi
        configs+=("$package")
    done
}

link_target() {
    local target=$1 link
    link=$(readlink "$target") || fail "Cannot read $target."
    [[ $link == /* ]] || link="${target%/*}/$link"
    realpath --canonicalize-missing --no-symlinks "$link" || fail "Cannot resolve $target."
}

# A failed restow can leave links from both the previous and pending dotfile lists.
remove_stale_links() {
    local list source target link package relative
    local -A selected=()
    for package in "${configs[@]}"; do
        selected[$package]=1
    done

    for list in "$state/links" "$state/links.pending"; do
        [[ -f $list ]] || continue
        while IFS= read -r -d '' source; do
            IFS= read -r -d '' relative || fail "Incomplete $list."
            package=${source%/"$relative"}
            [[ $package == "$stow_dir"/* ]] || fail "Invalid $list."
            [[ -z ${selected[$package]} || ! -e $source ]] || continue

            target="$HOME/$relative"
            [[ -L $target ]] || continue

            link=$(link_target "$target") || exit 1
            if [[ $link == "$source" ]]; then
                unlink "$target" || fail "Cannot remove $target."
            fi
        done <"$list" || fail "Cannot read $list."
    done

    for package in "$stow_dir"/*; do
        [[ -L $package && -z ${selected[$package]} ]] || continue
        unlink "$package" || fail "Cannot unregister $package."
        local generated="$state/generated/${package##*/}"
        if [[ -d $generated ]]; then
            rm --recursive --force -- "$generated" || fail "Cannot remove $generated."
        fi
    done
}

stow_package() {
    local package=$1 priority='--defer=.*'
    if [[ -n ${overrides[$package]} ]]; then
        priority='--override=.*'
    fi

    stow --dir="$stow_dir" --target="$HOME" --no-folding "$priority" "${@:2}" \
        --restow "${package##*/}" || fail "Check conflicts in $package."
}

create_directories() {
    local directory
    for directory in "${directories[@]}"; do
        mkdir --parents "$HOME/$directory" || fail "Cannot create $HOME/$directory."
    done
}

link_configs() {
    mkdir --parents "$HOME/.config" || fail 'Cannot create the configuration directory.'
    create_directories

    mv "$tmp/links" "$state/links.pending" || fail 'Cannot record pending dotfiles.'

    local package
    for package in "${configs[@]}"; do
        stow_package "$package"
    done

    mv "$state/links.pending" "$state/links" || fail 'Cannot save the dotfile list.'
}
