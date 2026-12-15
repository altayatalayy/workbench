# shellcheck shell=bash
: "${action:?}" "${profile:?}"

require_tools find git mktemp timeout
check_configs

if [[ $action == update ]]; then
    nix flake update --refresh || fail 'Cannot refresh flake.lock. Check the network.'
else
    configure_host
fi

nix build .#default --no-link --profile "$profile" || fail 'Cannot activate the Nix profile.'
export PATH="$profile/bin:$HOME/.local/bin:$PATH"
require_tools tmux nvim curl sh bash

tmp=$(mktemp --directory) || fail 'Cannot create the installation directory.'
trap 'rm --recursive --force -- "$tmp"' EXIT
link_configs "$tmp/links"

sync_tmux || exit 1
sync_editor
install_ai

echo 'Workbench is ready. Start a new login session.'
