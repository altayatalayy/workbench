# shellcheck shell=bash
setup_cli copilot

install() {
    export PREFIX="$HOME/.local"
    install_cli bash https://gh.io/copilot-install
}

clean() {
    remove_cli "$HOME/.local/bin/copilot" "$XDG_CACHE_HOME/copilot/pkg"
}
