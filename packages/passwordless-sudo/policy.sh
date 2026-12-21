# shellcheck shell=bash
fail() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

# Ubuntu 26.04 ships /etc/sudoers as 0644. An explicit path checks the syntax
# without requiring Workbench to change the distribution's file mode.
check_policy() {
    /usr/sbin/visudo -c -f "${1:-/etc/sudoers}"
}

manage_policy() (
    local directory=$1 user=$2 action=$3 staging
    local target="$directory/99-workbench"
    [[ $user =~ ^[a-z_][a-z0-9_-]*$ && $user != root ]] || fail 'Unsupported sudo username.'
    [[ -d $directory && ! -L $directory ]] || fail "Review $directory before proceeding."
    exec 8<"$directory" || fail "Cannot open $directory."
    flock 8 || fail "Cannot lock $directory."

    # Staging files are outside sudo's include set. Publish only a complete, validated rule.
    staging=$(mktemp -d "$directory/.workbench.XXXXXXXX") || fail 'Cannot stage sudo policy.'
    trap 'rm -f "$staging/rule"; rmdir "$staging"' EXIT
    printf '# Managed by Workbench\n%s ALL=(ALL:ALL) NOPASSWD: ALL\n' "$user" >"$staging/rule" \
        || fail 'Cannot write sudo policy.'
    chmod 0440 "$staging/rule" || fail 'Cannot set sudo policy permissions.'

    if [[ -e $target || -L $target ]]; then
        [[ -f $target && ! -L $target && $(stat -c %u:%g:%a "$target") == 0:0:440 ]] \
            || fail "Unexpected type or permissions at $target."
        cmp -s "$staging/rule" "$target" || fail "Review the existing policy at $target."
    elif [[ $action == remove ]]; then
        exit 0
    fi

    check_policy || fail 'Fix the existing sudoers policy first.'
    case $action in
        install)
            [[ ! -e $target ]] || exit 0
            check_policy "$staging/rule" || fail 'Invalid Workbench sudo policy.'
            ln -T "$staging/rule" "$target" || fail "Cannot create $target."
            if ! check_policy; then
                unlink "$target" || fail "Remove the invalid rule at $target."
                fail 'Rejected the new sudo policy.'
            fi
            ;;
        remove)
            unlink "$target" || fail "Cannot remove $target."
            if ! check_policy; then
                ln -T "$staging/rule" "$target" || fail "Cannot restore $target."
                fail 'Restored the previous sudo policy.'
            fi
            ;;
        *) fail 'Expected install or remove.' ;;
    esac
)

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    [[ $EUID == 0 && $SUDO_UID != 0 ]] || fail 'Run through sudo as a regular user.'
    [[ $(id -u -- "$SUDO_USER") == "$SUDO_UID" ]] || fail 'Unexpected sudo identity.'
    manage_policy /etc/sudoers.d "$SUDO_USER" "$1"
fi
