# shellcheck shell=bash
unset BWS_ACCESS_TOKEN

validate_bws() {
    local account=$1 token id
    shift
    export -n token
    IFS= read -r token || return 1

    for id in "$@"; do
        BWS_ACCESS_TOKEN="$token" bws secret get "$id" --output none >/dev/null \
            || fail "Check the token for $account and its access to $id."
    done
}

read_bws() {
    local account=$1 id=$2 response token value
    export -n token response value

    token=$(read_keyring bws "$account") || return 1
    if ! response=$(BWS_ACCESS_TOKEN="$token" bws secret get "$id" --output json); then
        echo "error: Cannot read BWS secret $id with account $account." >&2
        return 1
    fi

    if ! value=$(jq --exit-status --raw-output '.value | strings' <<<"$response") \
        || [[ -z $value ]]; then
        echo "error: BWS returned no secret value for $id." >&2
        return 1
    fi
    printf '%s' "$value"
}
