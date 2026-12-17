# shellcheck shell=bash
set +x

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

if [[ $1 == --provision ]]; then
    [[ -t 0 ]] || die 'Provision BWS from an interactive terminal.'
    IFS= read -r -s -p 'BWS machine access token: ' token || die 'Cannot read the token.'
    printf '\n' >&2
    [[ -n $token ]] || die 'The token cannot be empty.'

    printf '%s' "$token" | secret-tool store --label='Workbench BWS' service workbench-bws \
        || die 'Unlock the Secret Service keyring and retry.'
    exit 0
fi

[[ $# == 1 && $1 != -* ]] || die 'Usage: workbench-secret SECRET_ID | --provision'
if [[ -z $BWS_ACCESS_TOKEN ]]; then
    BWS_ACCESS_TOKEN=$(secret-tool lookup service workbench-bws) \
        || die 'Set BWS_ACCESS_TOKEN or run workbench-secret --provision.'
    [[ -n $BWS_ACCESS_TOKEN ]] || die 'The stored BWS token is empty.'
fi

response=$(BWS_ACCESS_TOKEN="$BWS_ACCESS_TOKEN" bws secret get "$1" --output json) \
    || die 'Cannot read the requested BWS secret.'
unset BWS_ACCESS_TOKEN
jq --exit-status --raw-output '.value | strings | select(length > 0)' <<<"$response" \
    || die 'BWS returned no secret value.'
