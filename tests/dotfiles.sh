#!/usr/bin/env bash

source tests/common.sh || exit 1
require_tools chmod cmp cp find ln mkdir mktemp mv readlink realpath rm stow touch unlink

root=$(mktemp --directory) || fail 'Cannot create the test directory.'
trap 'rm --recursive --force -- "$root"' EXIT

run_test() {
    local tmp="$root/$1"
    export HOME="$tmp/home"
    repo="$tmp/repo"
    state="$HOME/.local/state/workbench"
    config="$HOME/.config"
    packages="$repo/packages"

    mkdir --parents "$repo" "$state" "$config/git" || fail 'Cannot create the test checkout.'
    cp --recursive packages "$repo/" || fail 'Cannot copy the packages.'
    chmod --recursive u+w "$packages" || fail 'Cannot make the test packages writable.'
    source lifecycle/dotfiles.sh || exit 1

    echo "Running $1"
    "$1" || fail "$1 failed."
}

test_all_conflicts_are_reported() {
    local report conflict
    echo original >"$config/git/config" || fail 'Cannot create the original Git config.'
    echo local >"$HOME/.zshenv" || fail 'Cannot create the original Zsh config.'
    mkdir "$config/nvim" || fail 'Cannot create the Neovim directory.'

    if report=$(check_configs 2>&1); then
        fail 'Validation accepted existing configurations.'
    fi

    for conflict in .config/git/config .config/nvim .zshenv; do
        [[ $report == *"$conflict"* ]] || fail "Missing conflict for $conflict in $report"
    done
    [[ $(<"$config/git/config") == original ]] || fail 'Validation changed the Git config.'
    [[ ! -L $config/alacritty/alacritty.toml ]] || fail 'Validation linked Alacritty.'
    [[ -d $config/nvim && ! -L $config/nvim ]] || fail 'Validation replaced the Neovim directory.'
}

test_existing_directory_link_is_preserved() {
    mkdir "$tmp/old" || fail 'Cannot create the old Neovim directory.'
    ln --symbolic "$tmp/old" "$config/nvim" || fail 'Cannot link the old Neovim directory.'

    expect_failure '.config/nvim' check_configs

    [[ $(readlink "$config/nvim") == "$tmp/old" ]] || fail 'Replaced the existing link.'
    [[ ! -e $tmp/old/init.lua ]] || fail 'Wrote into the existing directory.'
}

test_install_and_checkout_ownership() {
    local nvim="$packages/neovim/dotfiles/.config/nvim"
    local git_config="$packages/git/dotfiles/.config/git/config"
    local original_repo=$repo

    check_configs
    link_configs "$tmp/links"

    [[ $config/nvim -ef $nvim ]] || fail 'Stow did not link the entire Neovim directory.'
    [[ $config/git/config -ef $git_config ]] || fail 'Stow did not link the Git config.'
    repo="$tmp/other" expect_failure "$original_repo" check_checkout
}

test_retry_after_partial_restow() {
    link_configs "$tmp/links"
    cp "$state/links" "$tmp/original-links" || fail 'Cannot save the original list.'
    touch "$packages/alacritty/dotfiles/.new" || fail 'Cannot add an Alacritty dotfile.'
    check_configs

    # Git fails after Alacritty has linked its new file.
    echo local >"$HOME/.conflict" || fail 'Cannot create a local file.'
    touch "$packages/git/dotfiles/.conflict" || fail 'Cannot create the late conflict.'
    expect_failure '.conflict' link_configs "$tmp/links"

    cmp "$tmp/original-links" "$state/links" || fail 'Failed restow replaced the dotfile list.'
    [[ -L $HOME/.new ]] || fail 'Expected Alacritty to be partially linked.'

    # Removing the package prevents Stow from cleaning up the pending link itself.
    mv "$packages/alacritty" "$tmp/alacritty" || fail 'Cannot simulate package removal.'
    rm "$HOME/.conflict" || fail 'Cannot clear the late conflict.'
    check_configs
    [[ -L $HOME/.new ]] || fail 'Validation removed a stale link.'

    link_configs "$tmp/links"

    [[ ! -L $HOME/.new ]] || fail 'Retry left a link from the failed restow.'
    [[ ! -L $config/alacritty/alacritty.toml ]] || fail 'Retry left the old Alacritty link.'
    [[ ! -e $state/links.pending ]] || fail 'Retry left a pending manifest.'
}

test_uninstall_preserves_user_files() {
    echo private >"$config/git/personal.config" || fail 'Cannot create private Git settings.'
    link_configs "$tmp/links"
    mv "$packages/git" "$tmp/git" || fail 'Cannot remove the Git package.'
    ln --symbolic --force "$tmp/local" "$config/git/ignore" || fail 'Cannot replace a managed link.'

    remove_stale_links
    stow_configs --delete

    [[ $(<"$config/git/personal.config") == private ]] || fail 'Private Git settings changed.'
    [[ $(readlink "$config/git/ignore") == "$tmp/local" ]] || fail 'Removed a user-owned link.'
    [[ ! -L $config/nvim ]] || fail 'Left Neovim linked.'
    [[ ! -L $config/git/config ]] || fail 'Left a link from the removed Git package.'
}

run_test test_all_conflicts_are_reported
run_test test_existing_directory_link_is_preserved
run_test test_install_and_checkout_ownership
run_test test_retry_after_partial_restow
run_test test_uninstall_preserves_user_files
