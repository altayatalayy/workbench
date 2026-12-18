# shellcheck shell=bash
: "${state:?}" "${profile:?}"

run_hooks() {
    local requested=$1 action next=${2:-} hook name records
    local hooks=() index
    mapfile -t hooks <"$profile/share/workbench/order" || fail 'Cannot read the hook order.'

    for index in "${!hooks[@]}"; do
        action=$requested
        if [[ $action == clean ]]; then
            name=${hooks[${#hooks[@]} - 1 - index]}
            # On a profile change, only clean groups that leave the installation.
            [[ -z $next || ! -x $next/share/workbench/lifecycle/$name ]] || continue
        else
            name=${hooks[index]}
        fi

        hook="$profile/share/workbench/lifecycle/$name"
        [[ -x $hook ]] || fail "Missing lifecycle hook $name."
        records="$state/records/$name"
        if [[ $action == clean ]]; then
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
