# shellcheck shell=bash
: "${state:?}" "${profile:?}"

run_hooks() {
    local action=$1 hook name records

    for hook in "$profile"/share/workbench/lifecycle/*; do
        [[ -x $hook ]] || fail "No lifecycle hooks found in $profile."
        name=${hook##*/}
        records="$state/records/$name"
        mkdir --parents "$records" || fail "Cannot create $records."

        echo "==> $name: $action"
        # Processes that outlive a hook must not hold the Workbench lock.
        WORKBENCH_RECORDS="$records" "$hook" "$action" 9<&- \
            || fail "The $name $action hook failed. Fix the error above and retry."

        if [[ $action == clean ]]; then
            rm --recursive --force -- "$records" || fail "Cannot remove $records."
        fi
    done
}
