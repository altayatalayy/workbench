# shellcheck shell=bash
# Usage: workbench-keyring get NAME prints the value and exits 3 if the entry is missing.
#        workbench-keyring store NAME stores standard input.
action=${1:-} name=${2:-}
[[ -n $name ]] || fail 'Usage: workbench-keyring get|store NAME'

lookup() {
    timeout 5 secret-tool lookup service workbench-keyring name "$name"
}

case $action in
    get)
        # secret-tool returns 1 for both missing entries and errors. Only errors write to stderr.
        { diagnostic=$(lookup 2>&1 >&3 3>&-); } 3>&1
        status=$?
        ((status != 0)) || exit 0
        ((status != 124)) || fail "Keyring lookup for $name timed out after 5 seconds."
        [[ $status != 1 || -n $diagnostic ]] || exit 3
        fail "Cannot read keyring entry $name. Unlock the keyring and retry." \
            "${diagnostic:-Status $status.}"
        ;;
    store)
        secret-tool store --label="Workbench $name" service workbench-keyring name "$name" \
            || fail "Cannot store $name in the keyring."
        ;;
    *) fail 'Usage: workbench-keyring get|store NAME' ;;
esac
