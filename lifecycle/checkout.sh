# shellcheck shell=bash
require_tools stow flock
repo=$(pwd -P) || fail 'Cannot locate the current directory.'
if [[ ! -f $repo/lifecycle/default.nix || ! -d $repo/packages ]]; then
    fail 'Run from the root of the Workbench checkout.'
fi

state="$HOME/.local/state/workbench"
profile="$state/profile"
fonts="$HOME/.local/share/fonts/workbench"
launcher="$HOME/.local/share/applications/workbench-alacritty.desktop"
if [[ -L $state ]]; then
    fail "Refusing to store backups through symlink $state."
fi
install --directory --mode=700 "$state" || fail "Cannot create $state."
exec 9>"$state/lock" || fail "Cannot open the lock in $state."
flock --nonblock 9 || fail 'Another Workbench command is running.'

if [[ -f $state/repo ]]; then
    owner=$(<"$state/repo") || fail "Cannot read $state/repo."
    [[ $owner == "$repo" ]] || fail "Run this command in the active checkout at $owner."
elif [[ $action == uninstall ]]; then
    echo 'Workbench is not installed.'
    exit 0
elif [[ -e $profile || -L $profile ]]; then
    fail "Unmanaged profile at $profile. Move it before installation."
fi

tmp=$(mktemp --directory) || fail 'Cannot create the installation directory.'
trap 'rm --recursive --force -- "$tmp"' EXIT
