#!/usr/bin/env bash
source lifecycle/common.sh || exit 1
source lifecycle/dotfiles.sh || exit 1
require_tools stow mktemp find

tmp=$(mktemp --directory) || fail 'Cannot create a test home.'
trap 'rm --recursive --force -- "$tmp"' EXIT
repo="$tmp/repo"
mkdir "$repo" || fail 'Cannot create the test checkout.'
cp --recursive packages "$repo/" || fail 'Cannot copy the packages.'
chmod --recursive u+w "$repo/packages" || fail 'Cannot prepare test packages.'
export HOME="$tmp/home"
state="$HOME/.local/state/workbench"
config="$HOME/.config"
mkdir --parents "$state" "$config/git" "$config/zsh" "$tmp/old" \
    || fail 'Cannot create test directories.'
ln --symbolic ../../old "$config/nvim" || fail 'Cannot link the old Neovim checkout.'
ln --symbolic ../../../old "$config/zsh/functions" || fail 'Cannot link old Zsh functions.'
echo original >"$config/git/config" || fail 'Cannot create the original Git config.'
echo private >"$config/git/personal.config" || fail 'Cannot create the private Git config.'
echo old >"$HOME/.zshenv" || fail 'Cannot write the old shell settings.'

link_configs
mv "$repo/packages/direnv" "$tmp/direnv" || fail 'Cannot simulate package removal.'
touch "$state/installed" || fail 'Cannot record the test installation.'
link_configs

[[ ! -L $config/direnv/direnvrc ]] || fail 'A deleted package left a broken link.'
mv "$repo/packages/shell" "$tmp/shell" || fail 'Cannot remove the shell package.'
ln --symbolic --force "$tmp/local" "$config/git/ignore" || fail 'Cannot replace a managed link.'

[[ $config/nvim -ef $repo/packages/neovim/dotfiles/.config/nvim ]] \
    || fail 'Stow did not link the entire Neovim directory.'
[[ $config/git/config -ef $repo/packages/git/dotfiles/.config/git/config ]] \
    || fail 'Stow did not link the Git config.'
[[ -L $config/zsh/functions/new_ticket && ! -e $tmp/old/new_ticket ]] \
    || fail 'Stow wrote into a linked directory.'
[[ $(<"$config/git/personal.config") == private ]] || fail 'Private Git settings changed.'

# A file added after install must survive a failed restore and its retry.
echo local >"$config/zsh/functions/local" || fail 'Cannot create the restore conflict.'
if (unlink_configs) 2>"$tmp/error"; then
    fail 'Uninstall overwrote a new local file.'
fi
grep --quiet 'Cannot restore' "$tmp/error" || fail 'Missing restore conflict message.'
[[ $(<"$config/zsh/functions/local") == local ]] || fail 'Lost the new file during restore.'
mv "$config/zsh/functions/local" "$tmp/local" || fail 'Cannot clear the conflict.'
unlink_configs

[[ $(readlink "$config/nvim") == ../../old ]] || fail 'Lost the original Neovim symlink.'
[[ $(readlink "$config/zsh/functions") == ../../../old ]] || fail 'Lost the nested symlink.'
[[ $(<"$config/git/config") == original ]] || fail 'Lost the original Git config.'
[[ $(<"$HOME/.zshenv") == old ]] || fail 'Lost the original Zsh settings.'
[[ ! -L $config/shell/env.sh ]] || fail 'A Workbench link remains after uninstall.'
[[ $(readlink "$config/git/ignore") == "$tmp/local" ]] || fail 'Removed a user-owned link.'
echo 'Stow install, conflict handling and restoration passed.'
