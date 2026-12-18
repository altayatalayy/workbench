# shellcheck shell=bash
lookup_keyring() {
    secret-tool lookup service "workbench-$1" name "$2"
}

read_keyring() {
    local value
    export -n value

    if ! value=$(lookup_keyring "$1" "$2") || [[ -z $value ]]; then
        echo "error: Unlock the keyring or run nix run .#secret -- provision $1 $2" >&2
        return 1
    fi
    printf '%s' "$value"
}

prompt_keyring() {
    local kind=$1 name=$2 value
    shift 2
    export -n value

    [[ -t 0 ]] || fail "Provision $name from an interactive terminal."
    IFS= read -r -s -p "Workbench $kind ($name): " value || fail 'Cannot read the secret.'
    printf '\n' >&2
    [[ -n $value ]] || fail 'The secret cannot be empty.'
    if (($#)); then
        printf '%s\n' "$value" | "$@" || fail "Cannot validate $name."
    fi

    printf '%s' "$value" | secret-tool store --label="Workbench $kind ($name)" \
        service "workbench-$kind" name "$name" || fail "Cannot store $name in the keyring."
}
