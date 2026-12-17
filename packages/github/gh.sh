# shellcheck shell=bash
: "${gh:?}" "${GITHUB_SECRET_ID:?}"

if [[ -z $GH_TOKEN && -z $GITHUB_TOKEN ]]; then
    profile=${WORKBENCH:-${XDG_STATE_HOME:-$HOME/.local/state}/workbench/profile}
    GH_TOKEN=$("$profile/bin/workbench-secret" "$GITHUB_SECRET_ID") || exit 1
    export GH_TOKEN
fi
unset BWS_ACCESS_TOKEN
exec "$gh" "$@"
