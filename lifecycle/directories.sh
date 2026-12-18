# shellcheck shell=bash
directories=()

read_directories() {
    mapfile -t directories <"$1/directories" || fail "Cannot read required directories."
}

check_directories() {
    local directory path failed=0
    for directory in "${directories[@]}"; do
        path=$directory
        while [[ -n $path ]]; do
            if [[ -n ${owners[$path]} || -L $HOME/$path ||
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

create_directories() {
    local directory
    for directory in "${directories[@]}"; do
        mkdir --parents "$HOME/$directory" || fail "Cannot create $HOME/$directory."
    done
}
