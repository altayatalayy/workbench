# shellcheck shell=bash
: "${action:?}"

check_user
require_tools nix stow flock

repo=$(pwd -P) || fail 'Cannot locate the current directory.'
[[ -f $repo/lifecycle/default.nix && -d $repo/packages ]] || fail 'Run from the Workbench root.'

state="$HOME/.local/state/workbench"
profile="$state/profile"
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
