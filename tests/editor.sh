#!/usr/bin/env bash

source lifecycle/common.sh || exit 1
require_tools cp ln mkdir mktemp nix rm timeout

data="${XDG_DATA_HOME:-$HOME/.local/share}/nvim"
[[ -d $data/site/pack && -d $data/mason/registries ]] \
    || fail 'This smoke test needs a populated vim.pack and Mason cache.'

bundle=$(nix build --no-link --print-out-paths .#default) || fail 'Cannot build Workbench.'
tmp=$(mktemp --directory) || fail 'Cannot create an editor test directory.'
trap 'rm --recursive --force -- "$tmp"' EXIT

export HOME="$tmp"
export XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data"
export XDG_CACHE_HOME="$tmp/cache" XDG_STATE_HOME="$tmp/state"
unset NVIM_APPNAME VIMINIT WORKBENCH_SYNC

nvim_data="$XDG_DATA_HOME/nvim"
mkdir --parents "$XDG_CONFIG_HOME" "$nvim_data/mason/bin" "$tmp/project" \
    || fail 'Cannot create editor test directories.'
cp --recursive packages/neovim/dotfiles/.config/nvim "$XDG_CONFIG_HOME/" \
    || fail 'Cannot copy the editor configuration.'
cp --recursive "$data/site" "$nvim_data/" || fail 'Cannot copy the plugin cache.'
cp --recursive "$data/mason/registries" "$nvim_data/mason/" || fail 'Cannot copy Mason data.'

for dir in "$tmp/project" "$nvim_data/mason/bin"; do
    ln --symbolic /bin/true "$dir/clangd" || fail 'Cannot prepare the test language server.'
done

cd "$tmp" || exit 1
export PATH="$tmp/project:$bundle/bin:$PATH"
timeout 30 nvim --headless \
    '+lua assert(vim.fn.exepath("clangd") == vim.env.HOME .. "/project/clangd")' \
    '+if !empty(v:errmsg) | cquit 1 | endif' +qa || fail 'Editor startup or PATH check failed.'
