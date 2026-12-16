#!/usr/bin/env bash

source tests/common.sh || exit 1
if [[ ! -f /.dockerenv || $HOME != /tmp/workbench-test ]]; then
    fail 'Use bash tests/container.sh to run this test in Docker.'
fi
: "${bundle:?}" "${install:?}" "${update:?}" "${uninstall:?}"

require_tools fc-match grep install ln mkdir python3 unlink

bin="$HOME/bin"
state="$HOME/.local/state/workbench"
local_git="$HOME/.config/git/local.config"

prepare_home() {
    local profile="$HOME/profile"
    local hooks="$profile/share/workbench/lifecycle"
    local resource tool hook

    mkdir --parents "$bin" "$profile/bin" "$hooks" "$HOME/.config/git" \
        || fail 'Cannot create fixture directories.'
    echo before >"$local_git" || fail 'Cannot create the original Git config.'

    # Use the real bundle for shell and desktop integration, with stand-ins for the hooks.
    for resource in "$bundle"/share/*; do
        [[ ${resource##*/} != workbench ]] || continue
        ln --symbolic "$resource" "$profile/share/" || fail "Cannot link $resource."
    done
    for tool in alacritty tmux zsh git fzf direnv; do
        ln --symbolic "$bundle/bin/$tool" "$profile/bin/$tool" || fail "Cannot link $tool."
    done
    for hook in first second; do
        install tests/fixtures/hook.sh "$hooks/$hook" || fail "Cannot prepare the $hook hook."
    done

    for tool in nix sudo apt-config; do
        install "tests/fixtures/$tool.sh" "$bin/$tool" || fail "Cannot prepare $tool."
    done

    export PATH="$bin:$PATH"
    export TERM=xterm-256color
}

expect_actions() {
    local expected actual

    expected=$(printf '%s\n' "$@")
    actual=$(<"$HOME/actions") || fail 'Cannot read the action log.'
    [[ $actual == "$expected" ]] || fail "Expected actions: $expected. Got: $actual"
    : >"$HOME/actions" || fail 'Cannot reset the action log.'
}

expect_entries() {
    local log=$1 entry
    shift

    for entry in "$@"; do
        grep --quiet --fixed-strings --line-regexp "$entry" "$log" \
            || fail "Missing $entry in $log"
    done
}

test_bootstrap() {
    local config="$HOME/.config/nix/nix.conf" first

    XDG_CONFIG_HOME="$HOME/ignored" expect_failure 'Check that Nix reads' bash bootstrap.sh
    bash bootstrap.sh || fail 'Cannot enable flakes for an existing Nix installation.'
    first=$(<"$config") || fail 'Missing Nix configuration.'
    bash bootstrap.sh || fail 'Cannot repeat bootstrap.'

    [[ $(<"$config") == "$first" ]] || fail 'Repeated bootstrap changed the Nix configuration.'
}

test_docker_conflicts() {
    install tests/fixtures/dpkg-query.sh "$bin/dpkg-query" || fail 'Cannot simulate conflicts.'

    expect_failure 'docker.io runc' "$install"

    [[ ! -e $HOME/host-log ]] || fail 'Modified packages before reporting conflicts.'
    unlink "$bin/dpkg-query" || fail 'Cannot clear the Docker conflicts.'
}

test_install_recovery() {
    FAIL_HOOK=second expect_failure 'The second install hook failed' "$install"
    [[ -L $state/profile ]] || fail 'Missing generation after a hook failure.'
    expect_actions 'nix build' 'first install'

    "$install" || fail 'Cannot retry a failed installation.'
    "$install" || fail 'Cannot repeat an installation.'

    [[ -L $HOME/.config/nvim ]] || fail 'Missing Neovim configuration.'
    expect_actions 'nix build' 'first install' 'second install' \
        'nix build' 'first install' 'second install'
}

test_ubuntu_settings() {
    expect_entries "$HOME/host-log" \
        /etc/apt/keyrings/docker.asc /etc/apt/sources.list.d/docker.sources \
        docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin \
        docker.service containerd.service usermod gjs \
        apt-daily.timer apt-daily-upgrade.timer unattended-upgrades.service
    grep --quiet 'Unattended-Upgrade "1"' "$HOME/apt-policy" || fail 'Daily upgrades are disabled.'
}

test_update() {
    : >"$HOME/host-log" || fail 'Cannot reset the host log.'

    FAIL_HOOK=first expect_failure 'The first update hook failed' "$update"
    expect_actions 'flake update' 'nix build'

    "$update" || fail 'Cannot update an installation.'
    expect_actions 'flake update' 'nix build' 'first update' 'second update'
    [[ ! -s $HOME/host-log ]] || fail 'Update attempted to change Ubuntu settings.'
}

test_desktop_login() (
    generator=/usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator
    settings=$(XDG_DATA_DIRS=/usr/share/gnome:/usr/share "$generator") \
        || fail 'Cannot generate the desktop environment.'
    while IFS= read -r setting; do
        case $setting in
            PATH=*) export PATH="${setting#*=}" ;;
            XDG_DATA_DIRS=*) export XDG_DATA_DIRS="${setting#*=}" ;;
        esac
    done <<<"$settings"

    [[ $(command -v alacritty) == "$state/profile/bin/alacritty" ]] || fail 'Missing Alacritty.'
    [[ :$XDG_DATA_DIRS: == *:/usr/share/gnome:* ]] || fail 'Lost existing XDG data directories.'
    python3 tests/desktop.py || fail 'Cannot discover Alacritty and its icon.'

    font=$(fc-match --format='%{file}' 'Hack Nerd Font') || fail 'Font lookup failed.'
    [[ $font == "$state/profile/share/fonts/"* ]] || fail "Unexpected font match: $font."
)

test_uninstall() {
    FAIL_HOOK=second expect_failure 'The second clean hook failed' "$uninstall"
    [[ -L $state/profile && -L $HOME/.config/nvim ]] || fail 'Continued after a failed hook.'
    expect_actions 'first clean'

    "$uninstall" || fail 'Cannot uninstall Workbench.'
    expect_actions 'first clean' 'second clean' 'profile wipe-history'

    [[ ! -L $HOME/.config/environment.d/99-workbench.conf ]] || fail 'Left desktop settings linked.'
    [[ ! -L $state/profile && ! -L $state/profile-1-link ]] || fail 'Left profile links behind.'
    [[ ! -L $HOME/.config/nvim ]] || fail 'Left Neovim linked.'
    [[ ! -e $state/records ]] || fail 'Left hook records behind.'

    # Simulate interruption after removing the generation but before unlinking the profile.
    ln --symbolic profile-1-link "$state/profile" || fail 'Cannot simulate interrupted removal.'
    "$uninstall" || fail 'Cannot resume uninstall.'
    [[ ! -L $state/profile ]] || fail 'Left a dangling profile.'

    "$uninstall" || fail 'Cannot repeat uninstall.'
    [[ $(<"$local_git") == before ]] || fail 'Lost the original Git config.'
}

prepare_home
test_bootstrap
expect_failure 'before updating' "$update"
test_docker_conflicts
test_install_recovery
test_ubuntu_settings
test_update
test_desktop_login || exit 1
test_uninstall

echo 'Ubuntu lifecycle and failure recovery passed.'
