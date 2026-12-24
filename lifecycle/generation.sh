# shellcheck shell=bash
: "${state:?}" "${profile:?}" "${repo:?}"
declare -a units hook_names

# Apply runs check_clean and clean of the previous generation, because only that one knows its
# resources. The arguments name the hooks and user units that stay.
check_clean() {
    local kept_hooks=$1 kept_units=$2 failed=0
    if [[ -n $TMUX && " ${units[*]} " == *' tmux.service '* &&
        " $kept_units " != *' tmux.service '* ]]; then
        echo 'Removing the tmux module ends its sessions. Run this command outside tmux.' >&2
        failed=1
    fi
    "$profile/share/workbench/hooks" check_clean "$kept_hooks" || failed=1
    return "$failed"
}

clean() {
    local kept_hooks=$1 kept_units=$2
    "$profile/share/workbench/hooks" clean "$kept_hooks" || exit 1
    stop_units "$kept_units"
}

uninstall() {
    check_clean '' '' || fail 'Nothing was removed. Resolve the problems above and retry.'
    clean '' ''
    unlink_dotfiles --all
    ((${#units[@]} == 0)) || systemctl --user daemon-reload \
        || fail 'Cannot reload systemd user units.'
}

# Find every conflict before changing anything. The steps of apply rely on the result.
check() {
    local next=$1 failed=0
    check_system || failed=1
    (check_dotfiles "$next/share/workbench/dotfiles") || failed=1
    if [[ -e $profile ]]; then
        "$profile/share/workbench/generation" check_clean "${hook_names[*]}" "${units[*]}" \
            || failed=1
    fi
    ((failed == 0)) || fail 'Nothing was installed. Resolve the conflicts above and retry.'
}

apply() {
    local next=$1
    if [[ -x $next/share/workbench/secrets ]]; then
        "$next/share/workbench/secrets" 9<&- || exit 1
    fi
    install_system

    if [[ -e $profile ]]; then
        "$profile/share/workbench/generation" clean "${hook_names[*]}" "${units[*]}" \
            || fail 'Cannot clean the previous generation.'
    fi

    printf '%s\n' "$repo" >"$state/checkout" || fail 'Cannot record the configuration checkout.'

    read_units
    nix build "$next" --no-link --profile "$profile" || fail 'Cannot activate the Nix profile.'

    link_dotfiles
    report_changed_units
    start_units
    "$profile/share/workbench/hooks" install || exit 1

    "$profile/share/workbench/healthcheck" 9<&- \
        || fail 'Workbench is installed, but not everything works.' \
            'Fix the errors above and run nix run .#healthcheck.'

    # The garbage collector keeps the packages of every generation in the history.
    nix profile wipe-history --profile "$profile" --older-than 30d \
        || fail 'Cannot remove old generations.'
}

case ${1:-} in
    check_clean) check_clean "$2" "$3" ;;
    clean) clean "$2" "$3" ;;
    uninstall) uninstall ;;
    check)
        check "$2"
        echo 'This configuration can be applied.'
        ;;
    apply)
        check "$2"
        apply "$2"
        echo 'Workbench is ready. Start a new login session.'
        ;;
    *) fail 'Invalid generation action.' ;;
esac
