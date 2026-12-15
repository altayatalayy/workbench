#!/usr/bin/env bash

source lifecycle/common.sh || exit 1
require_tools chmod cmp cp find grep ln mkdir mktemp mv readlink realpath rm rmdir stow touch unlink

tmp=$(mktemp --directory) || fail 'Cannot create a test home.'
trap 'rm --recursive --force -- "$tmp"' EXIT

repo="$tmp/repo"
mkdir "$repo" || fail 'Cannot create the test checkout.'
cp --recursive packages "$repo/" || fail 'Cannot copy the packages.'
chmod --recursive u+w "$repo/packages" || fail 'Cannot prepare test packages.'

export HOME="$tmp/home"
state="$HOME/.local/state/workbench"
config="$HOME/.config"
mkdir --parents "$state" "$config/git" "$config/nvim" "$tmp/old" || fail 'Cannot create fixtures.'
echo original >"$config/git/config" || fail 'Cannot create the original Git config.'
echo private >"$config/git/personal.config" || fail 'Cannot create the private Git config.'
echo local >"$HOME/.zshenv" || fail 'Cannot create the original Zsh config.'

source lifecycle/dotfiles.sh || exit 1

if (check_configs) 2>"$tmp/error"; then
    fail 'Installed over an existing file.'
fi
for conflict in .config/git/config .config/nvim .zshenv; do
    grep --fixed-strings --quiet "$conflict" "$tmp/error" || fail "Missing conflict for $conflict."
done

[[ $(<"$config/git/config") == original && ! -L $config/alacritty/alacritty.toml ]] \
    || fail 'Conflict detection changed the configuration.'
mv "$config/git/config" "$tmp/original" || fail 'Cannot clear the conflict.'
mv "$HOME/.zshenv" "$tmp/zshenv" || fail 'Cannot clear the Zsh conflict.'
rmdir "$config/nvim" || fail 'Neovim directory was modified.'

ln --symbolic ../../old "$config/nvim" || fail 'Cannot create a conflicting link.'
if (check_configs) 2>"$tmp/error"; then
    fail 'Installed over a linked directory.'
fi
[[ $(readlink "$config/nvim") == ../../old && ! -e $tmp/old/init.lua ]] \
    || fail 'Changed a linked directory.'
unlink "$config/nvim" || fail 'Cannot clear the conflict.'

check_configs
link_configs "$tmp/links"

if (repo="$tmp/other" check_checkout) 2>"$tmp/error"; then
    fail 'Accepted a different checkout.'
fi
grep --fixed-strings --quiet "$repo" "$tmp/error" || fail 'Missing original checkout path.'

# Introduce a conflict after validation so Stow stops after linking the first package.
cp "$state/links" "$tmp/original-links" || fail 'Cannot save the original list.'
added="$repo/packages/alacritty/dotfiles/.new"
touch "$added" || fail 'Cannot add a dotfile.'
check_configs

echo local >"$HOME/.conflict" || fail 'Cannot create a conflict.'
touch "$repo/packages/git/dotfiles/.conflict" || fail 'Cannot add a conflicting dotfile.'
if (link_configs "$tmp/links") 2>"$tmp/error"; then
    fail 'Stow accepted a conflict.'
fi
cmp "$tmp/original-links" "$state/links" || fail 'A failed restow replaced the dotfile list.'
[[ -L $HOME/.new ]] || fail 'Expected a partially linked package.'

mv "$added" "$tmp/new" || fail 'Cannot remove the new source.'
mv "$HOME/.conflict" "$tmp/conflict" || fail 'Cannot clear the conflict.'
mv "$repo/packages/direnv" "$tmp/direnv" || fail 'Cannot simulate package removal.'
check_configs
[[ -L $HOME/.new ]] || fail 'Validation removed a stale link.'

link_configs "$tmp/links"
[[ ! -L $HOME/.new && ! -e $state/links.pending ]] || fail 'Incomplete restow recovery.'
[[ ! -L $config/direnv/direnvrc ]] || fail 'A deleted package left a broken link.'
[[ $config/nvim -ef $repo/packages/neovim/dotfiles/.config/nvim ]] \
    || fail 'Stow did not link the entire Neovim directory.'
[[ $config/git/config -ef $repo/packages/git/dotfiles/.config/git/config ]] \
    || fail 'Stow did not link the Git config.'

mv "$repo/packages/shell" "$tmp/shell" || fail 'Cannot remove the shell package.'
ln --symbolic --force "$tmp/local" "$config/git/ignore" || fail 'Cannot replace a managed link.'
remove_stale_links
stow_configs --delete

[[ $(<"$config/git/personal.config") == private ]] || fail 'Private Git settings changed.'
[[ ! -L $config/nvim && ! -L $config/shell/env.sh ]] || fail 'A Workbench link remains.'
[[ $(readlink "$config/git/ignore") == "$tmp/local" ]] || fail 'Removed a user-owned link.'

echo 'Stow conflict handling, restow and removal passed.'
