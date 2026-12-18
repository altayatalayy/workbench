# shellcheck shell=bash
check_targets() {
    local list=$1 overrides=$2 source relative conflicts=0
    local -A owners=()

    # Separate Stow simulations cannot see collisions between selected groups.
    while IFS= read -r -d '' source; do
        IFS= read -r -d '' relative || fail 'Incomplete dotfile list.'
        if [[ -n ${owners[$relative]} && $source != "$overrides/"* ]]; then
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
