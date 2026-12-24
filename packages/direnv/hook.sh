# shellcheck shell=bash
: "${TRUSTED:?}" "${WORKBENCH_RECORDS:?}"

# Usage: run_stow [OPTION...]
# A file in overrides/ wins, because Stow defers to links that exist.
run_stow() {
    touch "$WORKBENCH_RECORDS/.stow" || fail "Cannot prepare $WORKBENCH_RECORDS."
    stow --dir="$WORKBENCH_RECORDS" --target="$HOME" --no-folding --defer='.*' "$@" trust
}

# Write absolute paths. direnv drops the trailing slash of a path that starts with ~/, and would
# also trust its siblings with the same prefix.
install() {
    local settings="$WORKBENCH_RECORDS/trust/.config/direnv"
    mkdir --parents "$settings" || fail "Cannot create $settings."
    jq --raw-output 'map(env.HOME + "/" + . + "/") | "[whitelist]\nprefix = \(.)"' \
        <<<"$TRUSTED" >"$settings/direnv.toml" || fail "Cannot write $settings/direnv.toml."
    run_stow || fail 'Cannot link the direnv settings.'
}

clean() {
    run_stow --delete || fail 'Cannot unlink the direnv settings.'
}
