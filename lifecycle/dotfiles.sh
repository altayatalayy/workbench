# shellcheck shell=bash
: "${state:?}" "${repo:?}"

stow_dir="$state/stow"
configs=()
projects=()
git_link="$HOME/.config/git/projects.config"
git_source="$state/profile/share/workbench/projects.config"
map_projects=0

owns_git_link() {
    [[ -L $git_link && $(readlink "$git_link") == "$git_source" ]]
}

check_checkout() {
    local checkout
    [[ -f $state/checkout ]] || return 0
    checkout=$(<"$state/checkout") || fail 'Cannot read the configuration checkout.'
    [[ $checkout == "$repo" ]] || fail "Run Workbench in $checkout."
}

read_configs() {
    local manifest=$1 path package
    mapfile -t projects <"$manifest/projects" || fail 'Cannot read project directories.'
    map_projects=0
    if [[ -f $manifest/projects.config ]]; then
        map_projects=1
    fi

    local -a sources
    mapfile -t sources <"$manifest/dotfiles" || fail 'Cannot read the dotfile groups.'
    if [[ -e $repo/overrides || -L $repo/overrides ]]; then
        sources+=("$repo/overrides")
    fi

    # Stow recognizes overrides only between packages under the same directory.
    mkdir --parents "$stow_dir" || fail 'Cannot create the Stow directory.'
    configs=()
    for path in "${sources[@]}"; do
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
    if ((! map_projects)) && owns_git_link; then
        unlink "$git_link" || fail "Cannot remove $git_link."
    fi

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

    if ((map_projects)); then
        relative=.config/git/projects.config
        if [[ -n ${owners[$relative]} ]] \
            || { [[ -e $git_link || -L $git_link ]] && ! owns_git_link; }; then
            printf 'Move %s before generating project mappings.\n' "$git_link" >&2
            conflicts=1
        fi
        owners[$relative]=$git_source
    fi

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

    for directory in "${projects[@]}"; do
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
    for directory in "${projects[@]}"; do
        mkdir --parents "$HOME/$directory" || fail "Cannot create $HOME/$directory."
    done

    mv "$tmp/links" "$state/links.pending" || fail 'Cannot record pending dotfiles.'

    local package
    for package in "${configs[@]}"; do
        stow_package "$package"
    done

    if ((map_projects)) && ! owns_git_link; then
        mkdir --parents "${git_link%/*}" || fail 'Cannot create the Git configuration directory.'
        ln --symbolic --no-target-directory "$git_source" "$git_link" \
            || fail "Cannot link $git_link."
    fi

    mv "$state/links.pending" "$state/links" || fail 'Cannot save the dotfile list.'
}
