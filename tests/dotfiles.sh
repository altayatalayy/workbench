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

    configs=("$packages"/*/dotfiles)
    echo "$repo" >"$state/checkout" || fail 'Cannot record the test checkout.'
    echo "Running $1"
    "$1" || fail "$1 failed."
}

test_all_conflicts_are_reported() {
    local report conflict
    projects=(blocked/sub .zshenv/child)
    map_projects=1
    touch "$HOME/blocked" "$git_link" || fail 'Cannot create project conflicts.'
    echo original >"$config/git/config" || fail 'Cannot create the original Git config.'
    echo local >"$HOME/.zshenv" || fail 'Cannot create the original Zsh config.'
    mkdir "$config/nvim" || fail 'Cannot create the Neovim directory.'

    if report=$(check_configs 2>&1); then
        fail 'Validation accepted existing configurations.'
    fi

    for conflict in .config/git/config .config/nvim .zshenv blocked/sub .zshenv/child \
        projects.config; do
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
    link_configs

    [[ $config/nvim -ef $nvim ]] || fail 'Stow did not link the entire Neovim directory.'
    [[ $config/git/config -ef $git_config ]] || fail 'Stow did not link the Git config.'
    repo="$tmp/other" expect_failure "$original_repo" check_checkout
}

test_retry_after_partial_restow() {
    check_configs
    link_configs
    cp "$state/links" "$tmp/original-links" || fail 'Cannot save the original list.'
    touch "$packages/alacritty/dotfiles/.new" || fail 'Cannot add an Alacritty dotfile.'
    check_configs

    # Git fails after Alacritty has linked its new file.
    echo local >"$HOME/.conflict" || fail 'Cannot create a local file.'
    touch "$packages/git/dotfiles/.conflict" || fail 'Cannot create the late conflict.'
    expect_failure '.conflict' link_configs

    cmp "$tmp/original-links" "$state/links" || fail 'Failed restow replaced the dotfile list.'
    [[ -L $HOME/.new ]] || fail 'Expected Alacritty to be partially linked.'

    # Removing the package prevents Stow from cleaning up the pending link itself.
    mv "$packages/alacritty" "$tmp/alacritty" || fail 'Cannot simulate package removal.'
    configs=("$packages"/*/dotfiles)
    rm "$HOME/.conflict" || fail 'Cannot clear the late conflict.'
    check_configs
    [[ -L $HOME/.new ]] || fail 'Validation removed a stale link.'
    link_configs

    [[ ! -L $HOME/.new ]] || fail 'Retry left a link from the failed restow.'
    [[ ! -L $config/alacritty/alacritty.toml ]] || fail 'Retry left the old Alacritty link.'
    [[ ! -e $state/links.pending ]] || fail 'Retry left a pending manifest.'
}

test_uninstall_preserves_user_files() {
    echo private >"$config/git/personal.config" || fail 'Cannot create private Git settings.'
    check_configs
    link_configs
    mv "$packages/git" "$tmp/git" || fail 'Cannot remove the Git package.'
    ln --symbolic --force "$tmp/local" "$config/git/ignore" || fail 'Cannot replace a managed link.'

    configs=()
    remove_stale_links

    [[ $(<"$config/git/personal.config") == private ]] || fail 'Private Git settings changed.'
    [[ $(readlink "$config/git/ignore") == "$tmp/local" ]] || fail 'Removed a user-owned link.'
    [[ ! -L $config/nvim ]] || fail 'Left Neovim linked.'
    [[ ! -L $config/git/config ]] || fail 'Left a link from the removed Git package.'
}

test_consumer_profiles() {
    local manifest="$tmp/manifest" personal="$repo/dotfiles"
    mkdir "$manifest" "$personal" || fail 'Cannot prepare the user module.'
    mv "$packages" "$manifest/defaults" || fail 'Cannot prepare default dotfiles.'
    printf 'git/dotfiles\ndotfiles\n' >"$manifest/dotfiles" || fail 'Cannot select groups.'
    touch "$manifest/projects" || fail 'Cannot create the project list.'
    echo custom >"$personal/.custom" || fail 'Cannot add a user dotfile.'

    read_configs "$manifest"
    check_configs
    link_configs
    [[ $(<"$HOME/.custom") == custom && -L $config/git/config ]] || fail 'Missing user links.'
    [[ ! -e $HOME/.zshenv ]] || fail 'Linked a disabled group.'

    echo edited >"$config/git/config" || fail 'Cannot edit a default.'
    read_configs "$manifest"
    [[ $(<"$config/git/config") == edited ]] || fail 'Overwrote a user edit.'
    touch "$repo/git/dotfiles/.custom" || fail 'Cannot create a duplicate target.'
    expect_failure 'Duplicate target .custom' check_configs

    echo dotfiles >"$manifest/dotfiles" || fail 'Cannot disable Git.'
    read_configs "$manifest"
    check_configs
    link_configs
    [[ ! -L $config/git/config && -L $HOME/.custom ]] || fail 'Incorrect profile switch.'
}

test_project_mappings() {
    : "${bundle:?}"
    local git_dir="$repo/dotfiles/.config/git" clients="$HOME/client projects" directory name
    ln --symbolic "$bundle" "$state/profile" || fail 'Cannot set the active profile.'
    mkdir --parents "$git_dir" || fail 'Cannot prepare user dotfiles.'
    for name in user company team; do
        printf '[user]\n    name = %s\n' "$name" >"$git_dir/$name.config" \
            || fail "Cannot set $name."
    done

    read_configs "$bundle/share/workbench"
    check_configs
    link_configs
    check_configs
    link_configs

    for directory in "$clients" "$clients/team" "$HOME/sandbox"; do
        [[ -d $directory ]] || fail "Missing $directory."
        git -C "$directory" init --quiet || fail "Cannot initialize $directory."
    done
    [[ $(git -C "$HOME/sandbox" config user.name) == user ]] || fail 'Missing user fallback.'
    [[ $(git -C "$clients" config user.name) == company ]] || fail 'Missing project override.'
    [[ $(git -C "$clients/team" config user.name) == team ]] || fail 'Wrong nested override.'
    git -C "$clients" config user.name repo || fail 'Cannot set the repository override.'
    [[ $(git -C "$clients" config user.name) == repo ]] || fail 'Ignored repository override.'

    map_projects=0
    remove_stale_links
    [[ ! -L $git_link && -d $clients/.git ]] || fail 'Incorrect project cleanup.'
    [[ $(git -C "$clients/team" config user.name) == user ]] || fail 'Stale project override.'
}

run_test test_project_mappings
run_test test_consumer_profiles
run_test test_all_conflicts_are_reported
run_test test_existing_directory_link_is_preserved
run_test test_install_and_checkout_ownership
run_test test_retry_after_partial_restow
run_test test_uninstall_preserves_user_files
