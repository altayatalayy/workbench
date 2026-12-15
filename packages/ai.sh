# shellcheck shell=bash
install_cli() {
    local name=$1 url=$2 interpreter=$3
    local bin="$HOME/.local/bin/$name" record="$state/ai-$name"
    local helper="$HOME/.local/bin/codex-code-mode-host"

    # Leave ownership with the user if an independent installer changed the launcher.
    if [[ -f $record ]]; then
        if [[ -e $bin ]] && ! sha256sum --status --check "$record"; then
            echo "Keeping the independently updated $name."
            return
        fi
        if [[ $action == install && -x $bin ]]; then
            return
        fi
    elif command -v "$name" >/dev/null || [[ -e $bin || -L $bin ]]; then
        echo "Using the existing $name."
        return
    fi

    curl --fail --silent --show-error --location --output "$tmp/$name" "$url" \
        || fail "Cannot download the $name installer from $url."
    if [[ $name == codex && ! -e $helper && ! -L $helper ]]; then
        touch "$state/track-codex-helper" || fail 'Cannot record Codex helper ownership.'
    fi
    PREFIX="$HOME/.local" CODEX_INSTALL_DIR="$HOME/.local/bin" "$interpreter" "$tmp/$name" \
        || fail "The $name installer failed."
    [[ -x $bin ]] || fail "The $name installer did not create $bin."
    sha256sum "$bin" >"$record" || fail "Cannot save the checksum for $bin."

    if [[ $name == codex && -f $state/track-codex-helper && -f $helper ]]; then
        sha256sum "$helper" >"$state/ai-codex-code-mode-host" \
            || fail "Cannot save the checksum for $helper."
    fi
}

install_ai() {
    mkdir --parents "$HOME/.local/bin" || fail 'Cannot create the local bin directory.'
    install_cli codex https://chatgpt.com/codex/install.sh sh
    install_cli claude https://claude.ai/install.sh bash
    install_cli copilot https://gh.io/copilot-install bash
}

uninstall_ai() {
    local name record
    for name in codex codex-code-mode-host claude copilot; do
        record="$state/ai-$name"
        [[ -f $record ]] || continue

        if sha256sum --status --check "$record"; then
            rm "$HOME/.local/bin/$name" || fail "Cannot remove the $name launcher."
        else
            echo "Skipping changed or missing $name."
        fi
        rm "$record" || fail "Cannot remove $record."
    done
    rm --force "$state/track-codex-helper" || fail 'Cannot clear Codex helper ownership.'
}
