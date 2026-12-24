# shellcheck shell=bash
declare -a names
declare -A paths restore_scripts
declare source source_password snapshots
: "${directory:?}" "${tmp:?}"

# The source can be read-only and can use another password than the configured folder.
read_source() {
    RESTIC_PASSWORD="$source_password" repository "$source" --no-lock "$@"
}

open_source() {
    local status
    [[ -f $source/config ]] || fail "No backup in $source."
    source_password=$RESTIC_PASSWORD
    read_source cat config >/dev/null 2>&1
    status=$?
    # Restic exits 12 for a wrong password.
    if ((status == 12)); then
        IFS= read -r -s -p "Password for $source: " source_password || fail 'Missing password.'
        echo >&2
    fi
    snapshots=$(read_source snapshots --json) || fail "Cannot read $source."
}

# Print the snapshots of one package, newest first.
list_snapshots() {
    jq --raw-output --arg name "$1" '
        reverse[] | select(.tags | index($name)) | [
            .id, .time, .summary.total_files_processed, .summary.total_bytes_processed,
            if .tags | index("before-restore") then "before restore" else "" end
        ] | @tsv' <<<"$snapshots"
}

# Copies made before a restore can contain the damage that the user wants to undo.
newest_snapshot() {
    local id label
    while IFS=$'\t' read -r id _ _ _ label; do
        [[ -z $label ]] || continue
        printf '%s' "$id"
        return 0
    done < <(list_snapshots "$1")
    return 1
}

list_packages() {
    local name time
    echo "Newest copies in $source:"
    while IFS=$'\t' read -r name time; do
        printf '  %-16s %s\n' "$name" "$(date --date="$time" '+%-d %b %Y %H:%M')"
    done < <(jq --raw-output '
        map(select(.tags | index("before-restore") | not)) | group_by(.tags)[]
        | last | [.tags[0], .time] | @tsv' <<<"$snapshots")
}

# Set $chosen to the snapshot that the user picks.
choose_snapshot() {
    local name=$1 id time files bytes label choice newest=
    local -a ids=()
    while IFS=$'\t' read -r id time files bytes label; do
        ids+=("$id")
        if [[ -z $label && -z $newest ]]; then
            newest=${#ids[@]}
            label=newest
        fi
        printf '%4d  %17s %8d files %9s  %s\n' "${#ids[@]}" \
            "$(date --date="$time" '+%-d %b %Y %H:%M')" "$files" \
            "$(numfmt --to=iec-i --suffix=B "$bytes")" "$label"
    done < <(list_snapshots "$name")
    ((${#ids[@]})) || fail "No copy of $name in $source."

    read -r -p "Which one?${newest:+ [$newest]} " choice || fail 'No copy chosen.'
    choice=${choice:-$newest}
    if [[ ! $choice =~ ^[1-9][0-9]{0,5}$ ]] || ((choice > ${#ids[@]})); then
        fail "Choose a number from 1 to ${#ids[@]}."
    fi
    chosen=${ids[choice - 1]}
}

restore_path() {
    local id=$1 path=$2 parent snapshot
    if ! read_source ls "$id" "/$path" | grep --quiet --fixed-strings --line-regexp "/$path"; then
        echo "$path is not in this copy."
        return 0
    fi

    # Restoring from the parent keeps the permissions of the directories above the path.
    parent=$(dirname -- "$path")
    snapshot=$id
    [[ $parent == . ]] || snapshot+=":$parent"
    mkdir --parents -- "$HOME/$parent" || return 1
    read_source restore "$snapshot" --include "/${path##*/}" --target "$HOME/$parent" >/dev/null
}

restore_package() (
    local name=$1 id=$2 path
    local script=${restore_scripts[$name]}
    local failure="Cannot restore $name. Fix the error above and retry."

    if ! save_package "$name" --tag before-restore; then
        confirm "Cannot save the current data of $name. Restore anyway?" || fail 'Restored nothing.'
    fi

    if [[ -n $script ]]; then
        mkdir "$tmp/restore" || fail "Cannot prepare $name."
        cd "$tmp/restore" || fail "Cannot prepare $name."
        trap 'rm --recursive --force -- "$tmp/restore"' EXIT
        read_source restore "$id" --target . >/dev/null || fail "$failure"
        run_script "$script" || fail "$failure"
    else
        while IFS= read -r path; do
            restore_path "$id" "$path" || fail "$failure"
        done <<<"${paths[$name]}"
    fi
    echo "$name: restored"
)

run_restore() {
    local name chosen
    source=$directory
    if [[ ${1:-} == */* ]]; then
        source=$1
        shift
    fi
    (($# <= 1)) || fail 'Usage: nix run .#restore [-- [/path/to/backup] [PACKAGE|all]]'
    name=${1:-}
    [[ -z $name || " ${names[*]} all " == *" $name "* ]] \
        || fail "Unknown package $name. Use: ${names[*]} all"

    open_source
    if [[ -z $name ]]; then
        list_packages
        return 0
    fi
    if [[ $name != all ]]; then
        choose_snapshot "$name"
        open_directory
        restore_package "$name" "$chosen"
        return
    fi

    list_packages
    confirm 'Restore these copies?' || fail 'Restored nothing.'
    open_directory
    for name in "${names[@]}"; do
        if chosen=$(newest_snapshot "$name"); then
            restore_package "$name" "$chosen" || exit 1
        fi
    done
}
