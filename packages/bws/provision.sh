# shellcheck shell=bash
provision_account() {
    local account=$1 id token
    shift
    export -n token

    [[ -t 0 ]] || fail "Provision $account from an interactive terminal."
    IFS= read -r -s -p "BWS access token for $account: " token || fail 'Cannot read the token.'
    printf '\n' >&2
    [[ -n $token ]] || fail 'The token cannot be empty.'

    for id in "$@"; do
        BWS_ACCESS_TOKEN="$token" bws secret get "$id" --output none >/dev/null \
            || fail "Check the token for $account and its access to $id."
    done

    printf '%s' "$token" | secret-tool store --label="Workbench BWS ($account)" \
        service workbench-bws account "$account" || fail "Cannot store the token for $account."
}
