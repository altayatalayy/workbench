#!/usr/bin/env bash

source tests/common.sh || exit 1
if [[ ! -f /.dockerenv || $HOME != /tmp/workbench-test ]]; then
    fail 'Use bash tests/container.sh to run this test in Docker.'
fi
: "${bundle:?}" "${install:?}" "${update:?}" "${uninstall:?}"

require_tools cp fc-match grep install ln mkdir python3 unlink

bin="$HOME/bin"
state="$HOME/.local/state/workbench"
user_git="$HOME/.config/git/user.config"

prepare_home() {
    local profile="$HOME/profile"
    local hooks="$profile/share/workbench/lifecycle"
    local resource tool hook

    mkdir --parents "$bin" "$profile/bin" "$hooks" "$HOME/.config/git" \
        || fail 'Cannot create fixture directories.'
    echo before >"$user_git" || fail 'Cannot create the original Git config.'

    # Use the real bundle for shell and desktop integration, with stand-ins for the hooks.
    for resource in "$bundle"/share/*; do
        [[ ${resource##*/} != workbench ]] || continue
        ln --symbolic "$resource" "$profile/share/" || fail "Cannot link $resource."
    done
    for tool in alacritty tmux zsh git fzf direnv ssh curl xz gpg; do
        ln --symbolic "$bundle/bin/$tool" "$profile/bin/$tool" || fail "Cannot link $tool."
    done
    printf 'first\nsecond\n' >"$hooks/../order" || fail 'Cannot set hook order.'
    cp "$bundle/share/workbench/host.sh" "$hooks/../" || fail 'Cannot copy host settings.'
    cp "$bundle/share/workbench/dotfiles" "$hooks/../" || fail 'Cannot copy dotfile groups.'
    echo projects/example >"$hooks/../directories" || fail 'Cannot set project directories.'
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
    local destination="$HOME/personal/my dotfiles"
    local git="$bundle/bin/git"

    expect_failure 'Usage:' bash bootstrap.sh desktop
    expect_failure 'Usage:' bash bootstrap.sh invalid "$destination"
    XDG_CONFIG_HOME="$HOME/ignored" expect_failure 'Check that Nix reads' \
        bash bootstrap.sh desktop "$destination"

    FAIL_INIT=1 expect_failure 'Cannot initialize the desktop template' \
        bash bootstrap.sh desktop "$destination"
    [[ ! -e $destination ]] || fail 'Published an incomplete template.'
    first=$(<"$config") || fail 'Missing Nix configuration.'

    bash -s -- desktop "$destination" <bootstrap.sh || fail 'Cannot retry bootstrap from stdin.'
    [[ ! -e $HOME/host-log ]] || fail 'Bootstrap used sudo with Nix already installed.'
    [[ $(<"$config") == "$first" ]] || fail 'Repeated bootstrap changed the Nix configuration.'

    [[ $("$git" -C "$destination" branch --show-current) == main ]] || fail 'Expected main.'
    "$git" -C "$destination" ls-files --error-unmatch flake.nix user.nix \
        || fail 'Missing staged template files.'
    local untracked
    untracked=$("$git" -C "$destination" ls-files --others) || fail 'Cannot check the template.'
    [[ -z $untracked ]] || fail 'Left untracked files.'

    echo custom >"$destination/user.nix" || fail 'Cannot edit the generated configuration.'
    expect_failure 'already exists' bash bootstrap.sh full "$destination"
    [[ $(<"$destination/user.nix") == custom ]] || fail 'Overwrote user settings.'
}

test_docker_conflicts() {
    install tests/fixtures/dpkg-query.sh "$bin/dpkg-query" || fail 'Cannot simulate conflicts.'

    expect_failure 'docker.io runc' "$install"

    [[ ! -e $HOME/host-log ]] || fail 'Modified packages before reporting conflicts.'
    unlink "$bin/dpkg-query" || fail 'Cannot clear the Docker conflicts.'
}

test_install_recovery() {
    FAIL_HOOK=second expect_failure 'The second install hook failed' "$install"
    [[ $(grep --count --line-regexp update "$HOME/host-log") == 1 ]] \
        || fail 'Expected one APT refresh per install.'
    [[ -L $state/profile ]] || fail 'Missing generation after a hook failure.'
    expect_actions 'nix build' 'first install'

    "$install" || fail 'Cannot retry a failed installation.'
    "$install" || fail 'Cannot repeat an installation.'

    [[ -L $HOME/.config/nvim/init.lua ]] || fail 'Missing Neovim configuration.'
    expect_actions 'nix build' 'first install' 'second install' \
        'nix build' 'first install' 'second install'
}

test_ubuntu_settings() {
    expect_entries "$HOME/host-log" \
        /etc/apt/keyrings/docker.asc /etc/apt/sources.list.d/docker.sources \
        docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin \
        docker.service containerd.service usermod gjs snapd netbird netbird.service \
        apt-daily.timer apt-daily-upgrade.timer unattended-upgrades.service
    if grep --quiet --extended-regexp '^(curl|xz-utils|openssh-client|gnupg|ncurses-term)$' \
        "$HOME/host-log"; then
        fail 'Requested a user tool through APT.'
    fi

    /usr/bin/apt-config --config-file "$HOME/apt-policy" dump >"$HOME/settings" \
        || fail 'Cannot read the installed APT policy.'
    expect_entries "$HOME/settings" 'APT::Periodic::Unattended-Upgrade "1";' \
        'APT::Periodic::Update-Package-Lists "1";' 'Unattended-Upgrade::Automatic-Reboot "false";'
}

test_update() {
    : >"$HOME/host-log" || fail 'Cannot reset the host log.'

    FAIL_HOOK=first expect_failure 'The first update hook failed' "$update"
    expect_actions 'flake update' 'nix build'

    "$update" || fail 'Cannot update an installation.'
    expect_actions 'flake update' 'nix build' 'first update' 'second update'
    [[ ! -s $HOME/host-log ]] || fail 'Update repeated unchanged host setup.'

    local old="$HOME/previous" manifest="$HOME/profile/share/workbench"
    cp --recursive "$HOME/profile" "$old" || fail 'Cannot save the current generation.'
    ln --symbolic --force --no-target-directory "$old" "$state/profile-1-link" \
        || fail 'Cannot keep the previous generation active.'
    unlink "$manifest/host.sh" || fail 'Cannot replace the host setup.'
    printf 'echo changed >>%q\n' "$HOME/host-log" >"$manifest/host.sh" \
        || fail 'Cannot change host setup.'
    install tests/fixtures/hook.sh "$manifest/lifecycle/third" || fail 'Cannot add a new hook.'
    echo third >>"$manifest/order" || fail 'Cannot register the new hook.'

    "$update" || fail 'Cannot apply changed host requirements.'
    expect_entries "$HOME/host-log" changed
    expect_actions 'flake update' 'nix build' 'first update' 'second update' 'third install'
}

test_desktop_login() (
    generator=/usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator
    settings=$(XDG_DATA_DIRS=/usr/share/gnome:/usr/share "$generator") \
        || fail 'Cannot generate the desktop environment.'
    while IFS= read -r setting; do
        case $setting in
            PATH=*) export PATH="${setting#*=}" ;;
            TERMINFO_DIRS=*) export TERMINFO_DIRS="${setting#*=}" ;;
            XDG_DATA_DIRS=*) export XDG_DATA_DIRS="${setting#*=}" ;;
        esac
    done <<<"$settings"

    [[ $(command -v alacritty) == "$state/profile/bin/alacritty" ]] || fail 'Missing Alacritty.'
    [[ :$XDG_DATA_DIRS: == *:/usr/share/gnome:* ]] || fail 'Lost existing XDG data directories.'
    for tool in ssh curl xz gpg; do
        [[ $(command -v "$tool") == "$state/profile/bin/$tool" ]] || fail "Missing $tool."
    done
    ssh -G -T -F /dev/null localhost >/dev/null || fail 'Cannot load SSH configuration.'
    for term in alacritty tmux-256color; do
        entry=$(/usr/bin/infocmp "$term") || fail "Cannot look up $term."
        [[ $entry == *"$state/profile/share/terminfo/"* ]] || fail "Wrong terminfo for $term."
    done

    python3 tests/desktop.py || fail 'Cannot discover Alacritty and its icon.'

    font=$(fc-match --format='%{file}' 'Hack Nerd Font') || fail 'Font lookup failed.'
    [[ $font == "$state/profile/share/fonts/"* ]] || fail "Unexpected font match: $font."
)

test_uninstall() {
    FAIL_HOOK=third expect_failure 'The third clean hook failed' "$uninstall"
    [[ -L $state/profile && -L $HOME/.config/nvim/init.lua ]] \
        || fail 'Continued after a failed hook.'
    expect_actions ''

    "$uninstall" || fail 'Cannot uninstall Workbench.'
    expect_actions 'third clean' 'second clean' 'first clean' 'profile wipe-history'

    [[ ! -L $HOME/.config/environment.d/99-workbench.conf ]] || fail 'Left desktop settings linked.'
    [[ ! -L $state/profile && ! -L $state/profile-1-link ]] || fail 'Left profile links behind.'
    [[ ! -L $HOME/.config/nvim/init.lua ]] || fail 'Left Neovim linked.'
    [[ -d $HOME/projects/example ]] || fail 'Missing project directory after uninstall.'

    # Simulate interruption after removing the generation but before unlinking the profile.
    ln --symbolic profile-1-link "$state/profile" || fail 'Cannot simulate interrupted removal.'
    "$uninstall" || fail 'Cannot resume uninstall.'
    [[ ! -L $state/profile ]] || fail 'Left a dangling profile.'

    "$uninstall" || fail 'Cannot repeat uninstall.'
    [[ $(<"$user_git") == before ]] || fail 'Lost the original Git config.'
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
