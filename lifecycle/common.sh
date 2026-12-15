# shellcheck shell=bash
fail() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

require_tools() {
    local tool
    for tool in "$@"; do
        command -v "$tool" >/dev/null || fail "Install $tool and check PATH."
    done
}
