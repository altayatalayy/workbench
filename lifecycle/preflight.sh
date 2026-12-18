# shellcheck shell=bash
check_platform() {
    # shellcheck disable=SC1091
    source /etc/os-release || fail 'Cannot read /etc/os-release.'
    local architecture
    architecture=$(uname --machine) || fail 'Cannot determine the host architecture.'
    [[ $ID-$VERSION_ID == "$1" && $architecture == "$2" ]] \
        || fail "Expected $1 on $2. Found $PRETTY_NAME on $architecture."
}

declare -a directories configs
declare -A overrides

check_directories() {
    local -n targets=$1
    local directory path failed=0
    for directory in "${directories[@]}"; do
        path=$directory
        while [[ -n $path ]]; do
            if [[ -n ${targets[$path]} || -L $HOME/$path ||
                (-e $HOME/$path && ! -d $HOME/$path) ]]; then
                printf 'Directory %s conflicts with %s.\n' "$directory" "$HOME/$path" >&2
                failed=1
                break
            fi
            [[ $path == */* ]] || break
            path=${path%/*}
        done
    done

    return "$failed"
}

check_targets() {
    local list=$1 source package relative conflicts=0
    local -A owners=()

    # Separate Stow simulations cannot see collisions between selected groups.
    while IFS= read -r -d '' source; do
        IFS= read -r -d '' relative || fail 'Incomplete dotfile list.'
        package=${source%/"$relative"}
        if [[ -n ${owners[$relative]} && -z ${overrides[$package]} ]]; then
            printf 'Duplicate target %s from %s and %s\n' "$relative" "${owners[$relative]}" \
                "$source" >&2
            conflicts=1
        fi
        owners[$relative]=$source
    done <"$list" || fail 'Cannot check dotfile targets.'

    # A file cannot override a directory, even when both are new.
    local path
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

    check_directories owners || conflicts=1

    return "$conflicts"
}

check_configs() {
    : "${tmp:?}" "${stow_dir:?}"
    local package report conflicts=0

    : >"$tmp/links" || fail 'Cannot create the dotfile list.'
    if ((${#configs[@]})); then
        find -H "${configs[@]}" \( -type f -o -type l \) \
            -printf '%p\0%P\0' >"$tmp/links" || fail 'Cannot list dotfiles.'
    fi

    check_targets "$tmp/links" || conflicts=1
    for package in "${configs[@]}"; do
        if ! report=$(stow_package "$package" --simulate 2>&1); then
            printf '%s\n' "$report" >&2
            conflicts=1
        fi
    done

    ((conflicts == 0)) || fail 'Resolve the configuration conflicts above and retry.'
}
