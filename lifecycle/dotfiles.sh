# shellcheck shell=bash
: "${state:?}" "${repo:?}"

stow_dir="$state/stow"
configs=()
directories=()

check_checkout() {
    local checkout
    [[ -f $state/checkout ]] || return 0
    checkout=$(<"$state/checkout") || fail 'Cannot read the configuration checkout.'
    [[ $checkout == "$repo" ]] || fail "Run Workbench in $checkout."
}

read_configs() {
    : "${tmp:?}"
    local manifest=$1 path package generated
    mapfile -t directories <"$manifest/directories" || fail 'Cannot read project directories.'

    local -a sources
    mapfile -t sources <"$manifest/dotfiles" || fail 'Cannot read the dotfile groups.'
    if [[ -e $repo/overrides || -L $repo/overrides ]]; then
        [[ -d $repo/overrides ]] || fail "Expected a directory at $repo/overrides."
        sources+=("$repo/overrides")
    fi

    # Stow recognizes overrides only between packages under the same directory.
    mkdir --parents "$stow_dir" || fail 'Cannot create the Stow directory.'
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
        configs+=("$package")
    done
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

            link=$(readlink "$target") || fail "Cannot read $target."
            [[ $link == /* ]] || link="${target%/*}/$link"
            link=$(realpath --canonicalize-missing --no-symlinks "$link") \
                || fail "Cannot resolve $target."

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
    if [[ $package == "$stow_dir/overrides" ]]; then
        priority='--override=.*'
    fi

    stow --dir="$stow_dir" --target="$HOME" --no-folding "$priority" "${@:2}" \
        --restow "${package##*/}" || fail "Check conflicts in $package."
}

check_configs() {
    : "${tmp:?}"
    local package report source relative conflicts=0
    local -A owners=()

    : >"$tmp/links" || fail 'Cannot create the dotfile list.'
    if ((${#configs[@]})); then
        find -H "${configs[@]}" \( -type f -o -type l \) \
            -printf '%p\0%P\0' >"$tmp/links" || fail 'Cannot list dotfiles.'
    fi

    # Separate Stow simulations cannot see collisions between selected groups.
    while IFS= read -r -d '' source; do
        IFS= read -r -d '' relative || fail 'Incomplete dotfile list.'
        if [[ -n ${owners[$relative]} && $source != "$stow_dir/overrides/"* ]]; then
            printf 'Duplicate target %s from %s and %s\n' "$relative" "${owners[$relative]}" \
                "$source" >&2
            conflicts=1
        fi
        owners[$relative]=$source
    done <"$tmp/links" || fail 'Cannot check dotfile targets.'

    # A file cannot override a directory, even when both are new.
    local directory path
    for relative in "${!owners[@]}"; do
        path=$relative
        while [[ $path == */* ]]; do
            path=${path%/*}
            if [[ -n ${owners[$path]} ]]; then
                printf 'Cannot link %s beneath file %s.\n' "$relative" "$path" >&2
                conflicts=1
                break
            fi
        done
    done

    for directory in "${directories[@]}"; do
        path=$directory
        while [[ -n $path ]]; do
            if [[ -n ${owners[$path]} || -L $HOME/$path ||
                (-e $HOME/$path && ! -d $HOME/$path) ]]; then
                printf 'Project %s conflicts with %s.\n' "$directory" "$HOME/$path" >&2
                conflicts=1
                break
            fi
            [[ $path == */* ]] || break
            path=${path%/*}
        done
    done

    for package in "${configs[@]}"; do
        if ! report=$(stow_package "$package" --simulate 2>&1); then
            printf '%s\n' "$report" >&2
            conflicts=1
        fi
    done

    ((conflicts == 0)) || fail 'Resolve the configuration conflicts above and retry.'
}

link_configs() {
    mkdir --parents "$HOME/.config" || fail 'Cannot create the configuration directory.'
    remove_stale_links

    local directory
    for directory in "${directories[@]}"; do
        mkdir --parents "$HOME/$directory" || fail "Cannot create $HOME/$directory."
    done

    mv "$tmp/links" "$state/links.pending" || fail 'Cannot record pending dotfiles.'

    local package
    for package in "${configs[@]}"; do
        stow_package "$package"
    done

    mv "$state/links.pending" "$state/links" || fail 'Cannot save the dotfile list.'
}
