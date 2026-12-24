# shellcheck shell=bash
: "${action:?}"

(($# == 0)) || fail "Usage: nix run .#$action"
check_user
require_tools nix

repo=$(pwd -P) || fail 'Cannot locate the current directory.'
[[ -f $repo/flake.nix ]] || fail 'Run from the configuration flake root.'

export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
[[ $XDG_CONFIG_HOME == "$HOME/.config" && $XDG_DATA_HOME == "$HOME/.local/share" ]] \
    || fail 'Unset XDG_CONFIG_HOME and XDG_DATA_HOME. Workbench links files in the default folders.'

state="$XDG_STATE_HOME/workbench"
profile="$state/profile"
export WORKBENCH="$profile"
[[ ! -L $state ]] || fail "Refusing to use a symlink at $state."
if [[ $action == apply || $action == uninstall ]]; then
    install --directory --mode=700 "$state" || fail "Cannot create $state."
    exec 9<"$state" || fail "Cannot open $state."
    flock --nonblock 9 || fail 'Another Workbench command is running.'
fi

if [[ -e $profile || -L $profile ]]; then
    [[ $(readlink "$profile") =~ ^profile-[0-9]+-link$ ]] || fail "Unexpected file at $profile."
fi

if [[ -f $state/checkout ]]; then
    checkout=$(<"$state/checkout") || fail 'Cannot read the configuration checkout.'
    [[ $checkout == "$repo" ]] || fail "Run Workbench in $checkout."
fi
export state profile repo

if [[ $action == healthcheck ]]; then
    [[ -e $profile ]] || fail 'Nothing is installed. Run nix run .#apply first.'
    exec "$profile/share/workbench/healthcheck"
fi

if [[ $action == uninstall ]]; then
    if [[ -e $profile ]]; then
        "$profile/share/workbench/generation" uninstall \
            || fail 'Cannot deactivate the current generation.'
    fi
    # Without these profile links, Nix can collect every generation.
    rm --recursive --force -- "$state" || fail "Cannot remove $state."
    echo 'Workbench removed. Nix, system packages and application data remain.'
    exit 0
fi

if [[ $action == check ]]; then
    # Simulate Stow in a private tree, even on a machine without a Workbench profile.
    tmp=$(mktemp --directory) || fail 'Cannot create a temporary directory.'
    state=$tmp
else
    # Keep staged files on the state filesystem for atomic replacement.
    tmp="$state/tmp"
    rm --recursive --force -- "$tmp" || fail "Cannot remove $tmp."
    mkdir "$tmp" || fail "Cannot create $tmp."
fi
trap 'rm --recursive --force -- "$tmp"' EXIT
next=$(nix build .#default --out-link "$tmp/next" --print-out-paths) \
    || fail 'Cannot build Workbench.'
"$next/share/workbench/generation" "$action" "$next" "$tmp" || exit 1
