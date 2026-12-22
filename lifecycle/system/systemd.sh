# shellcheck shell=bash
declare -a units enabled_units
declare -A previous_units
user_units="$HOME/.config/systemd/user"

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

read_units() {
    local unit
    for unit in "${units[@]}"; do
        [[ ! -L $user_units/$unit ]] || previous_units[$unit]=$(<"$user_units/$unit")
    done
}

# Restarting a unit can end the terminal that runs Workbench, so leave that to the user.
report_changed_units() {
    local unit
    local -a changed=()
    for unit in "${!previous_units[@]}"; do
        # systemd cannot restart a socket while its service runs, so sockets wait for a reboot.
        if [[ $unit != *.socket && $(<"$user_units/$unit") != "${previous_units[$unit]}" ]] \
            && systemctl --user is-active --quiet "$unit"; then
            changed+=("$unit")
        fi
    done
    ((${#changed[@]})) || return 0

    echo 'Some running units changed. They switch to the new version after a reboot. To switch now'
    echo 'and end the programs that they run, use:'
    echo "    systemctl --user restart ${changed[*]}"
}

start_units() {
    local unit
    ((${#units[@]})) || return 0
    systemctl --user daemon-reload || fail 'Cannot reload systemd user units.'
    for unit in "${enabled_units[@]}"; do
        systemctl --user start "$unit" || fail "Check systemctl --user status $unit."
    done
}

# Each generation stops its own units before the next one unlinks them.
stop_units() {
    local keep=$1 unit status
    local -a departing=()
    for unit in "${units[@]}"; do
        [[ " $keep " != *" $unit "* ]] || continue
        # A unit can outlive its file after an interrupted run, and systemd rejects a stop
        # request for unknown units.
        status=$(systemctl --user show --property=ActiveState --value "$unit") \
            || fail 'Sign in to a systemd user session.'
        [[ $status == inactive ]] || departing+=("$unit")
    done
    ((${#departing[@]})) || return 0

    # One request keeps a socket from starting its service again in between.
    systemctl --user stop "${departing[@]}" || fail "Cannot stop ${departing[*]}."
}
