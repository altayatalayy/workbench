# shellcheck shell=bash
# An exported empty value is an explicit choice too.
already_set() {
    while (($#)); do
        [[ ! -v $1 ]] || return 0
        shift
    done
    return 1
}

# Directory/profile pairs arrive deepest first.
directory_profile() {
    local home directory
    home=$(cd -P -- "$HOME" && pwd -P) || fail 'Cannot resolve HOME.'
    directory=$(pwd -P) || fail 'Cannot resolve the current directory.'
    while (($#)); do
        if [[ $directory/ == "$home/$1/"* ]]; then
            printf '%s' "$2"
            return
        fi
        shift 2
    done
}

activate_profile() {
    [[ -n ${WORKBENCH_PROFILE-enabled} ]] || return 0
    local wb_profile=${!1:-}
    if [[ -z $wb_profile && $# -gt 2 ]]; then
        wb_profile=$(directory_profile "${@:3}") || exit 1
    fi
    wb_profile=${wb_profile:-$2}
    [[ -n $wb_profile ]] || return 0
    if ! load_profile "$wb_profile"; then
        echo "warning: Cannot load $wb_profile for $1. Continuing without the profile." >&2
    fi
}
