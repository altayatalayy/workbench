# shellcheck shell=bash
# Usage: workbench-bws-PROFILE get ID prints a secret using the profile's token.
#        workbench-bws-PROFILE check ID verifies that the token on standard input can read it.
action=${1:-} id=${2:-}
[[ -n $id ]] || fail 'Usage: workbench-bws-PROFILE get|check ID'

request() {
    local status
    timeout 30 bws secret get "$id" --output "$1"
    status=$?
    ((status != 124)) || fail 'Bitwarden did not answer within 30 seconds.'
    ((status == 0)) || fail "Cannot read BWS secret $id. Check the token's access."
}

case $action in
    get)
        response=$(request json) || exit 1
        value=$(jq --exit-status --raw-output '.value | strings' <<<"$response") \
            && [[ -n $value ]] || fail "Bitwarden returned no value for $id."
        printf '%s' "$value"
        ;;
    check)
        BWS_ACCESS_TOKEN=$(cat) || fail 'Cannot read the token.'
        export BWS_ACCESS_TOKEN
        request none >/dev/null
        ;;
    *) fail 'Usage: workbench-bws-PROFILE get|check ID' ;;
esac
