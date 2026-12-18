# shellcheck shell=bash
check_system_file() {
    local target=$1 root=$2 link
    if [[ $(realpath --canonicalize-missing -- "$target") != "$target" || -L $target ]]; then
        echo "Refusing a symlink in $target." >&2
        return 1
    fi

    for link in "$root" "$root.pending"; do
        if [[ -e $link && ! -L $link ]]; then
            echo "Unexpected GC root: $link" >&2
            return 1
        fi
    done

    [[ -e $target ]] || return 0
    if [[ -f $target ]]; then
        for link in "$root" "$root.pending"; do
            if [[ -L $link ]] && cmp --silent "$target" "$link"; then
                return 0
            fi
        done
    fi

    echo "Review the unmanaged or modified file at $target." >&2
    return 1
}
