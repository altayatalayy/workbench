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
    local tpm="$HOME/.local/share/tmux/plugins/tpm"
    local tool

    mkdir --parents "$bin" "$profile/bin" "$tpm/bin" "$HOME/.config/git" \
        || fail 'Cannot create fixture directories.'
    echo before >"$local_git" || fail 'Cannot create the original Git config.'

    # Use the real bundle for shell and desktop integration, with offline stand-ins for installers.
    ln --symbolic "$bundle/share" "$profile/share" || fail 'Cannot link the bundle resources.'
    for tool in alacritty tmux zsh git fzf direnv; do
        ln --symbolic "$bundle/bin/$tool" "$profile/bin/$tool" || fail "Cannot link $tool."
    done

    for tool in nix sudo curl nvim apt-config; do
        install "tests/fixtures/$tool.sh" "$bin/$tool" || fail "Cannot prepare $tool."
    done
    install tests/fixtures/install_plugins.sh "$tpm/bin/install_plugins" \
        || fail 'Cannot set up TPM.'
    ln --symbolic install_plugins "$tpm/bin/update_plugins" || fail 'Cannot link the TPM updater.'
    ln --symbolic /bin/true "$tpm/tpm" || fail 'Cannot create TPM entry point.'
    ln --symbolic /bin/true "$bin/copilot" || fail 'Cannot simulate an existing Copilot install.'

    export PATH="$bin:$PATH"
    export TERM=xterm-256color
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
    FAIL_EDITOR=1 expect_failure 'Neovim setup failed' "$install"
    [[ -L $state/profile ]] || fail 'Missing generation after editor failure.'

    "$install" || fail 'Cannot retry a failed installation.'
    "$install" || fail 'Cannot repeat an installation.'

    [[ -L $HOME/.config/nvim ]] || fail 'Missing Neovim configuration.'
    expect_entries "$HOME/actions" install_plugins MasonToolsInstallSync
    [[ ! -e $HOME/.local/bin/copilot ]] || fail 'Reinstalled a user-owned CLI.'
}

test_ubuntu_settings() {
    expect_entries "$HOME/host-log" \
        /etc/apt/keyrings/docker.asc /etc/apt/sources.list.d/docker.sources \
        docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin \
        docker.service containerd.service \
        apt-daily.timer apt-daily-upgrade.timer unattended-upgrades.service
    grep --quiet 'Unattended-Upgrade "1"' "$HOME/apt-policy" || fail 'Daily upgrades are disabled.'
}

test_update() {
    : >"$HOME/actions" || fail 'Cannot reset the action log.'
    : >"$HOME/host-log" || fail 'Cannot reset the host log.'

    "$update" || fail 'Cannot update an installation.'

    [[ ! -s $HOME/host-log ]] || fail 'Update attempted to change Ubuntu settings.'
    expect_entries "$HOME/actions" \
        'flake update' update_plugins vim.pack.update MasonToolsUpdateSync codex claude
    [[ ! -e $HOME/.local/bin/copilot ]] || fail 'Update replaced a user-owned CLI.'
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
    : >"$HOME/actions" || fail 'Cannot reset the action log.'
    "$uninstall" || fail 'Cannot uninstall Workbench.'
    expect_entries "$HOME/actions" 'profile wipe-history'

    [[ ! -L $HOME/.config/environment.d/99-workbench.conf ]] || fail 'Left desktop settings linked.'
    [[ ! -L $state/profile && ! -L $state/profile-1-link ]] || fail 'Left profile links behind.'
    [[ ! -L $HOME/.config/nvim ]] || fail 'Left Neovim linked.'

    # Simulate interruption after removing the generation but before unlinking the profile.
    ln --symbolic profile-1-link "$state/profile" || fail 'Cannot simulate interrupted removal.'
    "$uninstall" || fail 'Cannot resume uninstall.'
    [[ ! -L $state/profile ]] || fail 'Left a dangling profile.'

    "$uninstall" || fail 'Cannot repeat uninstall.'
    [[ $(<"$local_git") == before ]] || fail 'Lost the original Git config.'
    [[ -x $HOME/.local/bin/claude && -x $HOME/.local/bin/codex ]] || fail 'Removed an AI tool.'
}

prepare_home
test_bootstrap
expect_failure 'before updating' "$update"
test_docker_conflicts
test_install_recovery
test_ubuntu_settings
test_update
test_desktop_login || exit 1
FAIL_CLI=codex expect_failure 'Cannot update codex' "$update"
test_uninstall

echo 'Ubuntu lifecycle and failure recovery passed.'
