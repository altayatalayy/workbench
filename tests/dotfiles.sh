#!/usr/bin/env bash

source tests/common.sh || exit 1
require_tools find ln mkdir mktemp mv readlink realpath rm stow touch unlink

root=$(mktemp --directory) || fail 'Cannot create the test directory.'
trap 'rm --recursive --force -- "$root"' EXIT

run_test() {
    local tmp="$root/$1"
    export HOME="$tmp/home"
    repo="$tmp/repo"
    state="$HOME/.local/state/workbench"
    config="$HOME/.config"
    packages="$tmp/packages"
    directories=()
    layers=()

    mkdir --parents "$repo" "$state" "$config" \
        "$packages/first/.config/example" "$packages/second" || fail 'Cannot prepare dotfiles.'
    touch "$packages/first/.config/example/"{config,ignore} \
        "$packages/second/.example" || fail 'Cannot create example files.'

    source lifecycle/dotfiles.sh || exit 1
    source lifecycle/preflight.sh || exit 1

    read_configs "$packages"/*
    echo "Running $1"
    "$1" || fail "$1 failed."
}

test_all_conflicts_are_reported() {
    local report conflict
    directories=(blocked/sub .config/example/ignore/child)
    touch "$HOME/blocked" || fail 'Cannot create project conflicts.'
    mkdir "$config/example" || fail 'Cannot create a config directory.'
    echo original >"$config/example/config" || fail 'Cannot create the original config.'
    echo local >"$HOME/.example" || fail 'Cannot create a conflicting file.'

    if report=$(check_configs 2>&1); then
        fail 'Validation accepted existing configurations.'
    fi

    for conflict in .config/example/config .example blocked/sub .config/example/ignore/child; do
        [[ $report == *"$conflict"* ]] || fail "Missing conflict for $conflict in $report"
    done
    [[ $(<"$config/example/config") == original ]] || fail 'Validation changed the config.'
    [[ ! -L $config/example/ignore ]] || fail 'Validation linked a file.'
    [[ -d $config/example && ! -L $config/example ]] || fail 'Changed directory.'
}

test_existing_directory_link_is_preserved() {
    mkdir "$tmp/old" || fail 'Cannot create the old config directory.'
    ln --symbolic "$tmp/old" "$config/example" || fail 'Cannot link the old config directory.'

    expect_failure '.config/example' check_configs

    [[ $(readlink "$config/example") == "$tmp/old" ]] || fail 'Replaced the existing link.'
    [[ ! -e $tmp/old/config ]] || fail 'Wrote into the existing directory.'
}

test_install() {
    local source="$packages/first/.config/example"

    check_configs
    link_configs

    [[ ! -L $config/example && $config/example/config -ef $source/config ]] \
        || fail 'Expected an individual link for config.'
}

test_retry_after_partial_restow() {
    check_configs
    link_configs
    touch "$packages/first/.new" || fail 'Cannot add a dotfile.'
    check_configs

    # The second package fails after the first has linked its new file.
    echo local >"$HOME/.conflict" || fail 'Cannot create a local file.'
    touch "$packages/second/.conflict" || fail 'Cannot create the late conflict.'
    expect_failure '.conflict' link_configs

    [[ -L $HOME/.new ]] || fail 'Expected the first package to be partially linked.'

    # Removing the package prevents Stow from cleaning up the pending link itself.
    mv "$packages/first" "$tmp/first" || fail 'Cannot simulate package removal.'
    read_configs "$packages"/*
    rm "$HOME/.conflict" || fail 'Cannot clear the late conflict.'
    check_configs
    [[ -L $HOME/.new ]] || fail 'Validation removed a stale link.'
    link_configs

    [[ ! -L $HOME/.new ]] || fail 'Retry left a link from the failed restow.'
    [[ ! -L $config/example/ignore ]] || fail 'Retry left the old link.'
}

test_uninstall_preserves_user_files() {
    mkdir "$config/example" || fail 'Cannot prepare user settings.'
    echo private >"$config/example/personal.config" || fail 'Cannot create private settings.'
    check_configs
    link_configs
    mv "$packages/first" "$tmp/first" || fail 'Cannot remove the first package.'
    ln --symbolic --force "$tmp/local" "$config/example/ignore" || fail 'Cannot replace link.'

    configs=()
    remove_stale_links

    [[ $(<"$config/example/personal.config") == private ]] || fail 'Private settings changed.'
    [[ $(readlink "$config/example/ignore") == "$tmp/local" ]] || fail 'Removed a user-owned link.'
    [[ ! -L $HOME/.example ]] || fail 'Left the second package linked.'
    [[ ! -L $config/example/config ]] || fail 'Left a link from the removed first package.'
}

test_overrides() {
    local local_dir="$repo/overrides" example="$config/example" lock="$config/example/state"
    check_configs
    link_configs
    echo local >"$lock" || fail 'Cannot write application state.'

    mkdir --parents "$local_dir/.config/example" || fail 'Cannot create overrides.'
    echo custom >"$local_dir/.config/example/config" || fail 'Cannot override a file.'
    echo extra >"$local_dir/.extra" || fail 'Cannot add a dotfile.'
    read_configs "$packages"/*
    check_configs
    link_configs
    [[ $example/config -ef $local_dir/.config/example/config ]] || fail 'Missing override.'
    [[ $example/ignore -ef $packages/first/.config/example/ignore ]] || fail 'Lost a default.'
    [[ $HOME/.extra -ef $local_dir/.extra ]] || fail 'Missing extra file.'

    mv "$packages/first" "$packages/first-next" || fail 'Cannot change generation.'
    echo newer >"$packages/first-next/.config/example/ignore" || fail 'Cannot change a default.'
    read_configs "$packages"/*
    check_configs
    link_configs
    [[ $(<"$example/config") == custom && $(<"$example/ignore") == newer ]] \
        || fail 'Update did not preserve precedence.'

    unlink "$local_dir/.config/example/config" || fail 'Cannot remove the override.'
    read_configs "$packages"/*
    check_configs
    link_configs
    [[ $example/config -ef $packages/first-next/.config/example/config ]] || fail 'Default lost.'

    mv "$local_dir" "$tmp/removed" || fail 'Cannot remove overrides.'
    read_configs "$packages"/*
    check_configs
    link_configs
    [[ ! -L $HOME/.extra ]] || fail 'Left an override linked.'
    [[ $(<"$lock") == local ]] || fail 'Changed application state.'
}

test_layers() {
    local personal="$tmp/personal" work="$repo/overrides"
    mkdir "$personal" "$work" || exit 1
    echo personal >"$personal/.example" || exit 1
    echo retained >"$personal/.other" || exit 1
    echo work >"$work/.example" || exit 1

    layers=("$personal")
    read_configs "$packages"/*
    check_configs
    link_configs
    [[ $(<"$HOME/.example") == work && $(<"$HOME/.other") == retained ]] \
        || fail 'Failed to compose overrides.'

    unlink "$work/.example" || exit 1
    read_configs "$packages"/*
    check_configs
    link_configs
    [[ $(<"$HOME/.example") == personal ]] || fail 'Missing fallback to personal override.'
}

test_override_conflicts() {
    mkdir "$repo/overrides" || fail 'Cannot create overrides.'
    touch "$repo/overrides/.config" || fail 'Cannot mask a directory.'
    read_configs "$packages"/*
    expect_failure '.config' check_configs

    mv "$repo/overrides/.config" "$repo/overrides/.example" || fail 'Cannot move the override.'
    echo private >"$HOME/.example" || fail 'Cannot create an unmanaged file.'
    expect_failure '.example' check_configs
    [[ $(<"$HOME/.example") == private ]] || fail 'Changed an unmanaged file.'
}

test_duplicate_modules() {
    touch "$packages/first/.example" || fail 'Cannot create a duplicate.'
    expect_failure '.example' check_configs
}

run_test test_layers
run_test test_overrides
run_test test_override_conflicts
run_test test_duplicate_modules
run_test test_all_conflicts_are_reported
run_test test_existing_directory_link_is_preserved
run_test test_install
run_test test_retry_after_partial_restow
run_test test_uninstall_preserves_user_files
