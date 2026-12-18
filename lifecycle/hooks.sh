# shellcheck shell=bash
declare -a order reverse_order
: "${state:?}" "${profile:?}"

run_hooks() {
    local requested=$1 action keep=${2:-} hook name records
    local -a hooks=()
    if [[ $requested == clean ]]; then
        hooks=("${reverse_order[@]}")
    else
        hooks=("${order[@]}")
    fi
    for name in "${hooks[@]}"; do
        action=$requested
        hook="$profile/share/workbench/lifecycle/$name"
        [[ -x $hook ]] || fail "Missing lifecycle hook $name."
        records="$state/records/$name"
        if [[ $action == clean ]]; then
            # On a profile change, only clean groups that leave the installation.
            [[ " $keep " != *" $name "* ]] || continue
            [[ -d $records ]] || continue
        elif [[ $action == install || ! -f $records/.complete ]]; then
            action=install
            mkdir --parents "$records" || fail "Cannot create $records."
            rm --force "$records/.complete" || fail "Cannot reset $name installation status."
        fi

        echo "==> $name: $action"
        # Processes that outlive a hook must not hold the Workbench lock.
        WORKBENCH_RECORDS="$records" "$hook" "$action" 9<&- \
            || fail "The $name $action hook failed. Fix the error above and retry."

        if [[ $action == clean ]]; then
            rm --recursive --force -- "$records" || fail "Cannot remove $records."
        elif [[ $action == install ]]; then
            touch "$records/.complete" || fail "Cannot record $name installation."
        fi
    done
}
