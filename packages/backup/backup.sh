# shellcheck shell=bash
declare -a names
: "${directory:?}"

# Refuse to replace anything except an older copy of this backup.
check_target() {
    local target=$1
    [[ -d ${target%/*}/ ]] || fail "Cannot find ${target%/*}."
    [[ $target/ != "$directory"/* ]] || fail 'Copy the backup outside its own folder.'
    [[ -e $target || -L $target ]] || return 0
    [[ -f $target/config ]] || fail "$target exists. Add a new folder name to this path."
    cmp --silent "$directory/config" "$target/config" \
        || fail "$target contains a different backup. Choose another folder."
}

copy_backup() {
    local target=$1 previous
    echo "Copying to $target"
    staged=$(mktemp --directory -- "$target.partial.XXXXXXXX") || fail "Cannot write to $target."
    cp --recursive -- "$directory/." "$staged" || fail "Cannot copy the backup to $target."
    repository "$staged" check --read-data >/dev/null || fail "The copy in $target is damaged."

    if [[ -e $target ]]; then
        previous="$staged.previous"
        mv --no-target-directory -- "$target" "$previous" || fail "Cannot replace $target."
    fi
    mv --no-target-directory -- "$staged" "$target" || fail "Cannot finish $target."
    staged=
    [[ -z $previous ]] || rm --recursive --force -- "$previous" || fail "Cannot remove $previous."
    # Finish writing before the user unplugs the disk.
    sync --file-system -- "$target" || fail "Cannot finish writing $target."
}

run_backup() {
    local target=${1:-} name failed=0
    (($# <= 1)) && [[ -z $target || $target == */* ]] \
        || fail 'Usage: nix run .#backup [-- /path/to/copy]'

    open_directory
    if [[ -n $target ]]; then
        target=$(realpath --canonicalize-missing -- "$target") || fail 'Cannot resolve the path.'
        check_target "$target"
    fi

    for name in "${names[@]}"; do
        save_package "$name" || failed=1
    done
    repository "$directory" forget --group-by tags --keep-within 7d --keep-weekly 4 \
        --keep-monthly 12 --prune >/dev/null || fail 'Cannot remove old copies.'

    [[ -z $target ]] || copy_backup "$target"
    ((failed == 0)) || fail 'Some packages were not saved. See the errors above.'
}
