# shellcheck shell=bash
link_desktop() {
    local source=$1 target=$2
    if [[ -L $target && $(readlink "$target") == "$source" ]]; then
        return
    fi
    [[ -e $source ]] || fail "Missing desktop resource: $source"
    ln --symbolic --no-target-directory "$source" "$target" \
        || fail "Cannot link $target. Check for an existing file."
}

require_tools nix
if [[ $action == update ]]; then
    [[ -f $state/installed ]] || fail 'Run nix run .#install before updating.'
    nix flake update --refresh || fail 'Cannot refresh flake.lock. Check the network.'
fi

printf '%s\n' "$repo" >"$state/repo" || fail "Cannot record the checkout in $state."
nix build .#default --out-link "$profile" || fail 'Cannot build the Workbench environment.'

configure_host

export PATH="$profile/bin:$HOME/.local/bin:$PATH"
require_tools git tmux nvim curl fc-cache sh bash
link_configs
mkdir --parents "${fonts%/*}" "${launcher%/*}" || fail 'Cannot create desktop directories.'
link_desktop "$profile/share/fonts" "$fonts"
link_desktop "$profile/share/applications/Alacritty.desktop" "$launcher"
fc-cache || fail 'Cannot refresh the font cache.'

sync_tmux || exit 1
sync_editor
install_ai
touch "$state/installed" || fail "Cannot record installation in $state."
echo 'Workbench is ready. Start a new login session.'
