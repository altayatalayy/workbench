# shellcheck shell=bash
: "${action:?}" "${profile:?}"

check_configs

if [[ $action == update ]]; then
    nix flake update --refresh || fail 'Cannot refresh flake.lock. Check the network.'
else
    configure_host
fi

nix build .#default --no-link --profile "$profile" || fail 'Cannot activate the Nix profile.'

tmp=$(mktemp --directory) || fail 'Cannot create the installation directory.'
trap 'rm --recursive --force -- "$tmp"' EXIT
link_configs "$tmp/links"

run_hooks "$action"

echo 'Workbench is ready. Start a new login session.'
