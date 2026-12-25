# shellcheck shell=bash
# Print a secret using its provider command. Providers exit 3 only for a missing entry.
read_secret() {
    local name=$1 storable=$2 value status
    shift 2
    export -n value

    value=$("$@" </dev/null)
    status=$?
    if ((status == 3)); then
        ((storable)) || fail "Secret $name does not exist."
        fail "Secret $name is missing. Run: nix run .#secret -- provision $name"
    fi
    # Providers explain failures on stderr. Preserve their diagnostic through nested reads.
    ((status == 0)) || return 1
    [[ -n $value ]] || fail "Secret $name is empty."
    printf '%s' "$value"
}
