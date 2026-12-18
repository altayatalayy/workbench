# shellcheck shell=bash
set +x
unset BWS_ACCESS_TOKEN

lookup_token() {
    secret-tool lookup service workbench-bws account "$1"
}

get_secret() {
    local account=$1 id=$2 response token value
    export -n token response value

    if ! token=$(lookup_token "$account") || [[ -z $token ]]; then
        echo "error: Unlock the keyring or run nix run .#secret -- provision $account" >&2
        return 1
    fi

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
