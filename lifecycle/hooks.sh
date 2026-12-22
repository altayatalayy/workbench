# shellcheck shell=bash
declare -a order reverse_order
: "${state:?}" "${profile:?}"

run_hooks() {
    local action=$1 keep=${2:-} name records
    local -a hooks=("${order[@]}")
    [[ $action != clean ]] || hooks=("${reverse_order[@]}")

    for name in "${hooks[@]}"; do
        records="$state/records/$name"
        if [[ $action == install ]]; then
            mkdir --parents "$records" || fail "Cannot create $records."
        elif [[ " $keep " == *" $name "* || ! -d $records ]]; then
            # On a profile change, only clean groups that leave the installation.
            continue
        fi

        echo "==> $name: $action"
        # Processes that outlive a hook must not hold the Workbench lock.
        WORKBENCH_RECORDS="$records" "$profile/share/workbench/lifecycle/$name" "$action" 9<&- \
            || fail "The $name $action hook failed. Fix the error above and retry."

        if [[ $action == clean ]]; then
            rm --recursive --force -- "$records" || fail "Cannot remove $records."
        fi
    done
}
