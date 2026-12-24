# shellcheck shell=bash
: "${state:?}" "${profile:?}" "${repo:?}"
declare -a sources units hook_names

join_groups() {
    local user memberships group
    user=$(id --user --name) || fail 'Cannot determine the current user.'
    # A login session can lag behind the group database.
    memberships=$(id --groups --name "$user") || fail "Cannot read the groups of $user."
    for group in "$@"; do
        [[ " $memberships " != *" $group "* ]] || continue
        sudo usermod --append --groups "$group" "$user" || fail "Cannot join $group."
    done
}

# Only exchange retained names. Each generation knows how to clean its own resources.
case ${1:-} in
    clean | uninstall)
        if [[ -n $TMUX && " ${units[*]} " == *' tmux.service '* &&
            " ${3:-} " != *' tmux.service '* ]]; then
            fail 'Removing the tmux module ends its sessions. Run this command outside tmux.'
        fi
        "$profile/share/workbench/hooks" clean "${2:-}" || exit 1
        stop_units "${3:-}"
        if [[ $1 == uninstall ]]; then
            remove_stale_links
            ((${#units[@]} == 0)) || systemctl --user daemon-reload \
                || fail 'Cannot reload systemd user units.'
        fi
        exit 0
        ;;
    check | apply)
        next=${2:?}
        export tmp=${3:?}
        ;;
    *) fail 'Invalid generation action.' ;;
esac

# Find every conflict before changing anything. The steps after this rely on the result.
failed=0
check_system || failed=1
read_configs "${sources[@]}"
(check_configs) || failed=1
((failed == 0)) || fail 'Nothing was installed. Resolve the conflicts above and retry.'
if [[ $1 == check ]]; then
    echo 'This configuration can be applied.'
    exit 0
fi

if [[ -x $next/share/workbench/secrets ]]; then
    "$next/share/workbench/secrets" 9<&- || exit 1
fi
install_system

if [[ -e $profile ]]; then
    "$profile/share/workbench/generation" clean "${hook_names[*]}" "${units[*]}" \
        || fail 'Cannot clean the previous generation.'
fi

printf '%s\n' "$repo" >"$state/checkout" || fail 'Cannot record the configuration checkout.'

# Unlink departing units while the active generation can still stop them after an interruption.
read_units
remove_stale_links
nix build "$next" --no-link --profile "$profile" || fail 'Cannot activate the Nix profile.'

link_configs
report_changed_units
start_units
"$profile/share/workbench/hooks" install || exit 1

"$profile/share/workbench/healthcheck" 9<&- \
    || fail 'Workbench is installed, but not everything works.' \
        'Fix the errors above and run nix run .#healthcheck.'
echo 'Workbench is ready. Start a new login session.'
