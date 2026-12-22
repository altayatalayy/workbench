# shellcheck shell=bash
: "${COMMAND:?}" "${INSTALLER:?}"

install() {
    local script

    # Vendor installers edit shell startup files when their target is missing from PATH.
    export PATH="$PATH:$HOME/.local/bin"

    # Run the command, because an interrupted installer can leave a broken file.
    if "$COMMAND" --version >/dev/null 2>&1; then
        return 0
    fi

    # Download the whole script first, so a lost connection cannot run half of it.
    script=$(curl --fail --silent --show-error --location --proto '=https' "$INSTALLER") \
        || fail "Cannot download the $COMMAND installer from $INSTALLER."
    CODEX_NON_INTERACTIVE=1 bash <<<"$script" || fail "The $COMMAND installer failed."
    "$COMMAND" --version || fail "The $COMMAND installer did not provide a working command."
}
