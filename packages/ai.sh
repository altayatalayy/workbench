# shellcheck shell=bash
install_cli() {
    : "${action:?}" "${tmp:?}"

    local name=$1 url=$2 interpreter=$3
    local bin="$HOME/.local/bin/$name" executable

    if executable=$(command -v "$name"); then
        if [[ $action == update && $executable == "$bin" ]]; then
            "$bin" update || fail "Cannot update $name."
        fi
        return 0
    elif [[ -e $bin || -L $bin ]]; then
        fail "Check the existing file at $bin."
    fi

    curl --fail --silent --show-error --location --output "$tmp/$name" "$url" \
        || fail "Cannot download the $name installer from $url."
    PREFIX="$HOME/.local" CODEX_INSTALL_DIR="$HOME/.local/bin" "$interpreter" "$tmp/$name" \
        || fail "The $name installer failed."
    [[ -x $bin ]] || fail "The $name installer did not create $bin."
}

install_ai() {
    mkdir --parents "$HOME/.local/bin" || fail 'Cannot create the local bin directory.'
    install_cli codex https://chatgpt.com/codex/install.sh sh
    install_cli claude https://claude.ai/install.sh bash
    install_cli copilot https://gh.io/copilot-install bash
}
