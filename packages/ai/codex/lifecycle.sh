# shellcheck shell=bash
setup_cli codex

install() {
    export CODEX_INSTALL_DIR="$HOME/.local/bin" CODEX_NON_INTERACTIVE=1
    install_cli sh https://chatgpt.com/codex/install.sh
}

clean() {
    local root="${CODEX_HOME:-$HOME/.codex}/packages/standalone"
    remove_cli "$root/" "$root"
}
