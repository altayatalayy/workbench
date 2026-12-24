# shellcheck shell=bash
declare -a order reverse_order
declare -A scripts
: "${state:?}"

# Usage: run_hooks install
#        run_hooks check_clean|clean KEPT_HOOKS
run_hooks() {
    local action=$1 kept=${2:-} name records failed=0
    local -a hooks=("${reverse_order[@]}")
    [[ $action != install ]] || hooks=("${order[@]}")

    for name in "${hooks[@]}"; do
        records="$state/records/$name"
        if [[ $action == install ]]; then
            mkdir --parents "$records" || fail "Cannot create $records."
        elif [[ " $kept " == *" $name "* || ! -d $records ]]; then
            # On a profile change, only clean groups that leave the installation.
            continue
        fi

        [[ $action == check_clean ]] || echo "==> $name: $action"
        # Processes that outlive a hook must not hold the Workbench lock.
        if ! WORKBENCH_RECORDS="$records" "${scripts[$name]}" "$action" 9<&-; then
            [[ $action == check_clean ]] \
                || fail "The $name $action hook failed. Fix the error above and retry."
            failed=1
        fi

        if [[ $action == clean ]]; then
            rm --recursive --force -- "$records" || fail "Cannot remove $records."
        fi
    done
    return "$failed"
}
