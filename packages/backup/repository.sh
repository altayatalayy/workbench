# shellcheck shell=bash
declare -A paths save_scripts
: "${directory:?}" "${RESTIC_PASSWORD:?}"

check_user
umask 077
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"

# Settings for the user's own repositories conflict with the arguments below.
unset RESTIC_REPOSITORY RESTIC_REPOSITORY_FILE RESTIC_PASSWORD_FILE RESTIC_PASSWORD_COMMAND

configured=$directory
[[ $directory == /* ]] || directory="$HOME/$directory"

tmp=$(mktemp --directory) || fail 'Cannot create a temporary directory.'
staged=
trap 'rm --recursive --force -- "$tmp" ${staged:+"$staged"}' EXIT

repository() {
    restic --no-cache --quiet --repo "$1" "${@:2}"
}

# Run a package script without the backup password or the lock.
run_script() (
    unset RESTIC_PASSWORD
    exec "$1" 9<&-
)

confirm() {
    local reply
    read -r -p "$1 [y/N] " reply
    [[ $reply == [yY]* ]]
}

# Create the backup folder on first use. Hold its lock until this command exits.
open_directory() {
    if [[ ! -e $directory ]]; then
        # An absolute path can be on a disk that is not mounted.
        [[ $configured != /* ]] || fail "Mount the disk of $directory or create this folder."
        mkdir --parents -- "$directory" || fail "Cannot create $directory."
    fi

    exec 9<"$directory" || fail "Cannot open $directory."
    if ! flock --nonblock 9; then
        echo 'Waiting for another backup or restore to finish.' >&2
        flock 9 || fail "Cannot lock $directory."
    fi
    directory=$(realpath -- "$directory") || fail "Cannot resolve $directory."

    if [[ -z $(find "$directory" -mindepth 1 -maxdepth 1 -print -quit) ]]; then
        repository "$directory" init >/dev/null || fail "Cannot create a backup in $directory."
        return 0
    fi
    [[ -f $directory/config ]] \
        || fail "$directory contains other files. Choose an empty folder."

    # An interrupted command leaves its lock behind. Restic keeps locks of running processes.
    repository "$directory" unlock >/dev/null \
        || fail "Cannot open $directory. Check the backup password."
}

# Save one package as a snapshot. Further arguments go to restic.
save_package() (
    local name=$1 path
    local script=${save_scripts[$name]}
    local -a selected=()
    shift

    if [[ -n $script ]]; then
        mkdir "$tmp/save" || fail "Cannot prepare $name."
        cd "$tmp/save" || fail "Cannot prepare $name."
        trap 'rm --recursive --force -- "$tmp/save"' EXIT
        run_script "$script" || fail "Cannot save $name."
        [[ -z $(find . -mindepth 1 -print -quit) ]] || selected=(.)
    else
        # Relative paths let another home directory restore this snapshot.
        cd "$HOME" || fail "Cannot enter $HOME."
        while IFS= read -r path; do
            [[ ! -L $path ]] || fail "$HOME/$path is a link. Back up its target instead."
            [[ ! -e $path ]] || selected+=("$path")
        done <<<"${paths[$name]}"
    fi

    if ((${#selected[@]} == 0)); then
        echo "$name: nothing to save"
        return 0
    fi
    repository "$directory" backup --skip-if-unchanged --group-by tags --tag "$name" "$@" \
        -- "${selected[@]}" || fail "Cannot save $name."
    echo "$name: saved"
)
