#!/usr/bin/env bash

source tests/common.sh || exit 1
require_tools find ln mkdir mktemp mv readlink realpath rm stow touch unlink

root=$(mktemp --directory) || fail 'Cannot create the test directory.'
trap 'rm --recursive --force -- "$root"' EXIT

run_test() {
    tmp="$root/$1"
    export HOME="$tmp/home"
    repo="$tmp/repo"
    state="$HOME/.local/state/workbench"
    profile="$state/profile"
    config="$HOME/.config"
    defaults="$profile/share/workbench/dotfiles"

    mkdir --parents "$repo" "$config" "$defaults/.config/example" "$defaults/projects/example" \
        || fail 'Cannot prepare dotfiles.'
    echo default >"$defaults/.config/example/config" || fail 'Cannot create a default.'
    touch "$defaults/.config/example/ignore" "$defaults/.example" \
        || fail 'Cannot create the defaults.'

    source modules/dotfiles/dotfiles.sh || exit 1
    echo "Running $1"
    ("$1") || fail "$1 failed."
}

relink() {
    check_dotfiles "$defaults" || fail 'Rejected valid dotfiles.'
    link_dotfiles
}

test_merge() {
    [[ $(<"${merged:?}/.first") == first && $(<"$merged/.shared/second") == second ]] \
        || fail 'Lost a file of a module.'
    [[ $(<"$merged/.shared/first") == work && $(<"$merged/.personal") == personal ]] \
        || fail 'Wrong order of overrides.'
    [[ -x $merged/.shared/first && ! -L $merged/.shared/first ]] || fail 'Changed the file type.'
    [[ -d $merged/projects/example ]] || fail 'Missing directory.'

    local message='dotfiles.second conflicts'
    [[ $(<"${duplicate:?}/testBuildFailure.log") == *"$message"* ]] || fail 'Unclear duplicate.'
}

test_all_conflicts_are_reported() {
    local report conflict
    touch "$HOME/projects" "$HOME/.example" || fail 'Cannot create conflicting files.'
    mkdir "$config/example" || fail 'Cannot create a config directory.'
    echo original >"$config/example/config" || fail 'Cannot create the original config.'

    if report=$(check_dotfiles "$defaults" 2>&1); then
        fail 'Validation accepted existing configurations.'
    fi

    for conflict in .config/example/config .example projects; do
        [[ $report == *"target $conflict "* ]] || fail "Missing conflict for $conflict in $report"
    done
    [[ $(<"$config/example/config") == original ]] || fail 'Validation changed the config.'
    [[ ! -L $config/example/ignore ]] || fail 'Validation linked a file.'
}

test_existing_directory_link_is_preserved() {
    mkdir "$tmp/old" || fail 'Cannot create the old config directory.'
    ln --symbolic "$tmp/old" "$config/example" || fail 'Cannot link the old config directory.'

    expect_failure '.config/example' check_dotfiles "$defaults"

    [[ $(readlink "$config/example") == "$tmp/old" ]] || fail 'Replaced the existing link.'
    [[ ! -e $tmp/old/config ]] || fail 'Wrote into the existing directory.'
}

test_install() {
    relink
    [[ ! -L $config/example && $config/example/config -ef $defaults/.config/example/config ]] \
        || fail 'Expected an individual link for config.'
    [[ -d $HOME/projects/example ]] || fail 'Missing directory.'
}

test_update() {
    relink
    echo state >"$config/example/state" || fail 'Cannot write application state.'
    mv "$defaults/.example" "$defaults/.renamed" || fail 'Cannot rename a default.'
    unlink "$defaults/.config/example/ignore" || fail 'Cannot remove a default.'
    # A file can become a directory.
    mkdir "$defaults/.config/example/ignore" || fail 'Cannot create a directory.'
    touch "$defaults/.config/example/ignore/child" || fail 'Cannot create a default.'

    relink
    [[ ! -L $HOME/.example && -L $HOME/.renamed ]] || fail 'Left the old name linked.'
    [[ -L $config/example/ignore/child ]] || fail 'Did not replace a file with a directory.'
    [[ $(<"$config/example/state") == state ]] || fail 'Changed application state.'
}

test_retry_after_failed_link() {
    relink
    unlink "$defaults/.example" || fail 'Cannot remove a default.'
    touch "$defaults/.new" "$HOME/.new" || fail 'Cannot create a late conflict.'
    expect_failure '.new' link_dotfiles

    unlink "$HOME/.new" || fail 'Cannot clear the late conflict.'
    relink
    [[ ! -L $HOME/.example && -L $HOME/.new ]] || fail 'Retry left the old links.'
}

test_uninstall_preserves_user_files() {
    echo private >"$HOME/private" || fail 'Cannot create a private file.'
    relink
    touch "$config/example/personal.config" || fail 'Cannot create private settings.'
    ln --symbolic --force "$HOME/private" "$config/example/ignore" || fail 'Cannot replace a link.'

    unlink_dotfiles --all

    [[ -f $config/example/personal.config ]] || fail 'Removed private settings.'
    [[ $(<"$config/example/ignore") == private ]] || fail 'Removed a user-owned link.'
    [[ ! -L $HOME/.example && ! -L $config/example/config ]] || fail 'Left a file linked.'
}

test_overrides() {
    local overrides="$repo/overrides"
    relink

    mkdir --parents "$overrides/.config/example" || fail 'Cannot create overrides.'
    echo custom >"$overrides/.config/example/config" || fail 'Cannot override a file.'
    touch "$overrides/.extra" || fail 'Cannot add a dotfile.'
    relink
    [[ $(<"$config/example/config") == custom ]] || fail 'Missing override.'
    [[ $config/example/ignore -ef $defaults/.config/example/ignore ]] || fail 'Lost a default.'
    [[ $HOME/.extra -ef $overrides/.extra ]] || fail 'Missing extra file.'

    unlink "$overrides/.config/example/config" || fail 'Cannot remove the override.'
    relink
    [[ $(<"$config/example/config") == default ]] || fail 'Default lost.'

    rm --recursive "$overrides" || fail 'Cannot remove overrides.'
    relink
    [[ ! -L $HOME/.extra ]] || fail 'Left an override linked.'
}

test_override_conflicts() {
    mkdir "$repo/overrides" || fail 'Cannot create overrides.'
    touch "$repo/overrides/.config" || fail 'Cannot mask a directory.'
    expect_failure '.config' check_dotfiles "$defaults"

    unlink "$repo/overrides/.config" || fail 'Cannot remove the override.'
    mkdir "$repo/overrides/.example" || fail 'Cannot mask a file.'
    expect_failure 'overrides/.example cannot replace' check_dotfiles "$defaults"

    rmdir "$repo/overrides/.example" "$repo/overrides" || fail 'Cannot remove overrides.'
    touch "$repo/overrides" || fail 'Cannot create a file.'
    expect_failure 'Expected a directory' check_dotfiles "$defaults"
}

test_merge
run_test test_all_conflicts_are_reported
run_test test_existing_directory_link_is_preserved
run_test test_install
run_test test_update
run_test test_retry_after_failed_link
run_test test_uninstall_preserves_user_files
run_test test_overrides
run_test test_override_conflicts
