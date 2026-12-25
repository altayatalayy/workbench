# shellcheck shell=bash
declare -a secret_names
: "${secret_choices:?}"

provision_secret() {
    local name=$1 value
    export -n value

    known_secret "$name" || fail "Unknown secret $name. Use: $secret_choices"
    [[ -t 0 ]] || fail "Run nix run .#secret -- provision $name in an interactive terminal."
    IFS= read -r -s -p "Workbench secret $name: " value || fail 'Cannot read the secret.'
    printf '\n' >&2
    [[ -n $value ]] || fail 'The secret cannot be empty.'

    store_secret "$name"
}

# Prompt only for confirmed missing entries.
ensure_secrets() {
    local name status
    for name in "${secret_names[@]}"; do
        get_secret "$name" >/dev/null </dev/null && continue
        status=$?
        ((status == 3)) || fail "Cannot check $name. Fix the error above and retry."
        provision_secret "$name"
    done
}
