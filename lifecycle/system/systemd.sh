# shellcheck shell=bash
: "${state:?}" "${stow_dir:?}"

enable_units() {
    local unit
    for unit in "$@"; do
        if systemctl is-enabled --quiet "$unit" && systemctl is-active --quiet "$unit"; then
            continue
        fi
        sudo systemctl enable --now "$unit" || fail "Check systemctl status $unit."
        if ! systemctl is-enabled --quiet "$unit" || ! systemctl is-active --quiet "$unit"; then
            fail "Expected $unit to be enabled and active."
        fi
    done
}

# Track each successful restart separately so a failed restart is retried.
start_units() {
    local unit path current record service
    mkdir --parents "$state/units" || fail 'Cannot create the unit records.'
    systemctl --user daemon-reload || fail 'Cannot reload systemd user units.'
    for unit in "$@"; do
        path="$HOME/.config/systemd/user/$unit"
        record="$state/units/$unit"
        current=$(sha256sum <"$path") || fail "Cannot read $path."
        if [[ -f $record && $(<"$record") == "$current" ]] \
            && systemctl --user is-active --quiet "$unit"; then
            continue
        fi
        # systemd refuses to restart a socket while its service runs. Keep the record stale.
        service=${unit%.socket}.service
        if [[ $unit == *.socket ]] && systemctl --user is-active --quiet "$service"; then
            echo "Changes to $unit apply after $service stops." >&2
            continue
        fi

        systemctl --user restart "$unit" || fail "Cannot restart $unit."
        systemctl --user is-active --quiet "$unit" || fail "Check systemctl --user status $unit."
        printf '%s\n' "$current" >"$record" || fail "Cannot record $unit."
    done
}

stop_units() {
    local keep=$1 unit path
    shift
    [[ -d $state/units ]] || return 0
    systemctl --user show-environment >/dev/null || fail 'Sign in to a systemd user session.'
    for unit in "$@"; do
        [[ " $keep " != *" $unit "* ]] || continue
        path="$HOME/.config/systemd/user/$unit"
        if [[ -L $path && $(link_target "$path") == "$stow_dir/"* ]] \
            && systemctl --user is-active --quiet "$unit"; then
            systemctl --user stop "$unit" || fail "Cannot stop $unit."
        fi
        rm --force -- "$state/units/$unit" || fail "Cannot clear the record for $unit."
    done
}

reload_removed_units() {
    [[ -d $state/units ]] || return 0
    systemctl --user daemon-reload || fail 'Cannot reload systemd user units.'
    rmdir "$state/units" || fail 'Cannot clear the unit records.'
}
