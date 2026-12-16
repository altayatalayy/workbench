# shellcheck shell=bash
: "${XDG_CACHE_HOME:?}" "${XDG_DATA_HOME:?}" "${XDG_STATE_HOME:?}" "${WORKBENCH_RECORDS:?}"

bin="$HOME/.local/bin"

# Vendor installers edit shell startup files when their target is missing from PATH.
export PATH="$PATH:$bin"
export PREFIX="$HOME/.local" CODEX_INSTALL_DIR="$bin" CODEX_NON_INTERACTIVE=1

install_cli() {
    local name=$1 interpreter=$2 url=$3
    local command="$bin/$1" record="$WORKBENCH_RECORDS/$1" existing installer

    if [[ -e $record ]]; then
        [[ ! -x $command ]] || return 0
    elif existing=$(command -v "$name") || [[ -e $command || -L $command ]]; then
        echo "Keeping the existing $name at ${existing:-$command}."
        return 0
    fi

    installer=$(curl --fail --silent --show-error --location "$url") \
        || fail "Cannot download the $name installer from $url."

    # Record ownership first so that clean() covers an interrupted installer.
    touch "$record" || fail "Cannot write $record."
    "$interpreter" <<<"$installer" || fail "The $name installer failed."
    [[ -x $command ]] || fail "The $name installer did not create $command."
}

# Remove the command only while it still belongs to the vendor installation.
remove_cli() {
    local name=$1 installation=$2 command="$bin/$1" target
    shift 2

    [[ -e $WORKBENCH_RECORDS/$name ]] || return 0

    target=$(readlink "$command") || target=$command
    if [[ $target == "$installation"* ]]; then
        rm --force -- "$command" || fail "Cannot remove $command."
    fi
    rm --recursive --force -- "$@" || fail "Cannot remove the $name installation."
}

install() {
    mkdir --parents "$bin" || fail "Cannot create $bin."
    install_cli codex sh https://chatgpt.com/codex/install.sh
    install_cli claude bash https://claude.ai/install.sh
    install_cli copilot bash https://gh.io/copilot-install
}

update() {
    local name

    for name in codex claude copilot; do
        [[ -e $WORKBENCH_RECORDS/$name && -x $bin/$name ]] || continue
        "$bin/$name" update || fail "Cannot update $name."
    done
    install
}

clean() {
    local codex="${CODEX_HOME:-$HOME/.codex}/packages/standalone"
    local claude="$XDG_DATA_HOME/claude"

    remove_cli codex "$codex/" "$codex"
    remove_cli claude "$claude/" "$claude" \
        "$XDG_CACHE_HOME/claude/staging" "$XDG_STATE_HOME/claude/locks"
    remove_cli copilot "$bin/copilot" "$XDG_CACHE_HOME/copilot/pkg"
}
