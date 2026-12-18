# shellcheck shell=bash
setup_cli claude

install() {
    install_cli bash https://claude.ai/install.sh
}

clean() {
    local root="$XDG_DATA_HOME/claude"
    remove_cli "$root/" "$root" "$XDG_CACHE_HOME/claude/staging" "$XDG_STATE_HOME/claude/locks"
}
