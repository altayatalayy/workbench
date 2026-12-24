# shellcheck shell=bash
# Usage: check_system_file TARGET GC_ROOT [PATH_CREATED_BY_THE_FILE...]
check_system_file() {
    local target=$1 root=$2 link path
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

    if [[ ! -e $target ]]; then
        for path in "${@:3}"; do
            if [[ -e $path || -L $path ]]; then
                echo "Another program manages $path." >&2
                return 1
            fi
        done
        return 0
    fi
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
