# shellcheck shell=bash
: "${action:?}" "${profile:?}" "${repo:?}" "${state:?}"

if [[ $action == update ]]; then
    nix flake update --refresh || fail 'Cannot refresh flake.lock. Check the network.'
fi

tmp=$(mktemp --directory) || fail 'Cannot create the installation directory.'
trap 'rm --recursive --force -- "$tmp"' EXIT

# Inspect the exact generation before changing the host or switching the profile.
next=$(nix build .#default --out-link "$tmp/next" --print-out-paths) \
    || fail 'Cannot build Workbench.'
read_configs "$next/share/workbench"
check_configs

host="$next/share/workbench/host.sh"
if [[ $action == install || ! $host -ef $profile/share/workbench/host.sh ]]; then
    # shellcheck disable=SC1090
    (source "$host") || fail 'Cannot apply the host configuration.'
fi

if [[ -e $profile ]]; then
    run_hooks clean "$next"
fi
printf '%s\n' "$repo" >"$state/checkout" || fail 'Cannot record the configuration checkout.'
nix build "$next" --no-link --profile "$profile" || fail 'Cannot activate the Nix profile.'

link_configs
run_hooks "$action"

echo 'Workbench is ready. Start a new login session.'
