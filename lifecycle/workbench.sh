# shellcheck shell=bash
: "${action:?}"

check_user
require_tools nix

repo=$(pwd -P) || fail 'Cannot locate the current directory.'
[[ -f $repo/flake.nix ]] || fail 'Run from the configuration flake root.'

export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
[[ $XDG_CONFIG_HOME == "$HOME/.config" ]] \
    || fail "Unset XDG_CONFIG_HOME. Workbench links dotfiles in $HOME/.config."

state="$XDG_STATE_HOME/workbench"
profile="$state/profile"
export WORKBENCH="$profile"
[[ ! -L $state ]] || fail "Refusing to use a symlink at $state."
install --directory --mode=700 "$state" || fail "Cannot create $state."
exec 9<"$state" || fail "Cannot open $state."
flock --nonblock 9 || fail 'Another Workbench command is running.'

if [[ -L $profile ]]; then
    generation=$(readlink "$profile") || fail 'Cannot read the current generation.'
    [[ $generation =~ ^profile-[0-9]+-link$ ]] || fail "Unexpected profile at $profile."
elif [[ -e $profile ]]; then
    fail "Unexpected file at $profile."
elif [[ $action == update ]]; then
    fail 'Run nix run .#install before updating.'
elif [[ $action == uninstall ]]; then
    echo 'Workbench is not installed.'
    exit 0
fi

if [[ -f $state/checkout ]]; then
    checkout=$(<"$state/checkout") || fail 'Cannot read the configuration checkout.'
    [[ $checkout == "$repo" ]] || fail "Run Workbench in $checkout."
fi
export state profile repo

if [[ $action == uninstall ]]; then
    if [[ -e $profile ]]; then
        "$profile/share/workbench/generation" uninstall \
            || fail 'Cannot deactivate the current generation.'
        nix profile wipe-history --profile "$profile" || fail 'Cannot remove old generations.'
        unlink "$state/$generation" || fail 'Cannot remove the current generation.'
    fi
    # A retry may find only the dangling profile link.
    unlink "$profile" || fail 'Cannot unlink the Workbench profile.'
    echo 'Workbench removed. Nix, host settings, host packages and application data remain.'
    exit 0
fi

if [[ $action == update ]]; then
    nix flake update --refresh || fail 'Cannot refresh flake.lock. Check the network.'
fi

tmp=$(mktemp --directory) || fail 'Cannot create the installation directory.'
trap 'rm --recursive --force -- "$tmp"' EXIT
next=$(nix build .#default --out-link "$tmp/next" --print-out-paths) \
    || fail 'Cannot build Workbench.'
"$next/share/workbench/generation" "$action" "$next" "$tmp" \
    || fail 'Cannot activate Workbench.'
