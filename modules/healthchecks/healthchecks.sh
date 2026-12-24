# shellcheck shell=bash
declare -a system_units user_units idle_system_units idle_user_units names
declare -A healthchecks
failed=0

export PATH="${WORKBENCH:?}/bin:$HOME/.local/bin:$PATH"

passed() {
    echo "ok      $1"
}

failed() {
    echo "FAILED  $1" >&2
    failed=1
}

# All units that are still starting get 30 seconds together.
is_active() {
    local state type
    type=$(systemctl "$1" show --property=Type --value -- "$2") || return 1
    while true; do
        state=$(systemctl "$1" show --property=ActiveState --value -- "$2") || return 1
        case $type/$state in
            */active | oneshot/inactive) return 0 ;;
            */activating) ((SECONDS < 30)) || return 1 ;;
            *) return 1 ;;
        esac
        sleep 1
    done
}

has_not_failed() {
    ! systemctl "$1" is-failed --quiet -- "$2"
}

# Usage: check_units CHECK --system|--user [UNIT...]
check_units() {
    local check=$1 scope=$2 unit
    for unit in "${@:3}"; do
        if "$check" "$scope" "$unit"; then
            passed "$unit"
        else
            systemctl "$scope" status --no-pager --full --lines=10 -- "$unit" >&2
            failed "$unit"
        fi
    done
}

check_scripts() {
    local name output status
    for name in "${names[@]}"; do
        output=$(timeout 60 "${healthchecks[$name]}" 2>&1 </dev/null)
        status=$?
        if ((status == 0)); then
            passed "$name"
            continue
        fi
        ((status != 124)) || output+=$'\nNo answer within 60 seconds.'
        printf '%s\n' "$output" >&2
        failed "$name"
    done
}

check_units is_active --system "${system_units[@]}"
check_units is_active --user "${user_units[@]}"
# Units that run on demand or finish their work only have to be free of errors.
check_units has_not_failed --system "${idle_system_units[@]}"
check_units has_not_failed --user "${idle_user_units[@]}"
check_scripts

((failed == 0)) || fail 'Some healthchecks failed.'
