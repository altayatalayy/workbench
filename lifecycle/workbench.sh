# shellcheck shell=bash
: "${action:?}"

check_user
require_tools nix

repo=$(pwd -P) || fail 'Cannot locate the current directory.'
[[ -f $repo/lifecycle/default.nix && -d $repo/packages ]] || fail 'Run from the Workbench root.'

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
