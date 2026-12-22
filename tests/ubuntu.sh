#!/usr/bin/env bash

source tests/common.sh || exit 1
if [[ ! -f /.dockerenv || $HOME != /tmp/workbench-test ]]; then
    fail 'Use bash tests/container.sh to run this test in Docker.'
fi
: "${bundle:?}" "${apply:?}" "${uninstall:?}"

require_tools cmp cp fc-match grep install ln mkdir python3 sed unlink

bin="$HOME/bin"
state="$HOME/.local/state/workbench"
user_git="$HOME/.config/git/user.config"

prepare_home() {
    local tool
    mkdir --parents "$bin" "$HOME/.config/git" || fail 'Cannot create fixture directories.'
    echo before >"$user_git" || fail 'Cannot create the original Git config.'

    for tool in nix sudo apt-config systemctl dpkg-query snap; do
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

    grep --quiet --fixed-strings "platform = \"${platform:?}\"" "$destination/user.nix" \
        || fail 'Bootstrap selected the wrong release.'

    echo custom >"$destination/user.nix" || fail 'Cannot edit the generated configuration.'
    expect_failure 'already exists' bash bootstrap.sh full "$destination"
    [[ $(<"$destination/user.nix") == custom ]] || fail 'Overwrote user settings.'
}

test_host_conflicts() {
    expect_failure 'Usage: nix run .#apply' "$apply" --dry-run
    mkdir --parents "$HOME/.local/state/recall" || exit 1
    ln --symbolic independent "$HOME/.local/state/recall/profile" || exit 1
    expect_failure 'standalone Recall' "$apply"
    unlink "$HOME/.local/state/recall/profile" || exit 1

    install -D /bin/true "$HOME/.local/bin/nvim" || exit 1
    expect_failure 'hide the Workbench versions: nvim' "$apply"
    unlink "$HOME/.local/bin/nvim" || exit 1

    CONFLICTS=1 expect_failure 'docker.io runc' "$apply"

    "$bundle/bin/tmux" -f /dev/null new-session -d || fail 'Cannot start a tmux server.'
    expect_failure 'tmux server runs outside systemd' "$apply"
    "$bundle/bin/tmux" kill-server || fail 'Cannot stop the tmux server.'

    [[ ! -e $HOME/host-log ]] || fail 'Modified packages before reporting conflicts.'
}

test_apply_recovery() {
    SNAP_DOWN=1 expect_failure 'Check snapd' "$apply"
    [[ ! -f $HOME/snap-chromium ]] || fail 'Installed a snap after a failed query.'

    FAIL_UNIT=recall-tickets.timer expect_failure 'status recall-tickets.timer' "$apply"
    expect_actions 'nix build'
    FAIL_HOOK=second expect_failure 'The second install hook failed' "$apply"
    [[ $(grep --count --line-regexp update "$HOME/host-log") == 1 ]] \
        || fail 'Repeated APT installation on retry.'
    [[ -f $HOME/snap-chromium ]] || fail 'Missing Chromium snap.'
    [[ -L $state/profile ]] || fail 'Missing generation after a hook failure.'
    expect_actions 'nix build' 'first install'

    "$apply" || fail 'Cannot retry a failed apply.'
    "$apply" || fail 'Cannot repeat apply.'

    # Check enablement on disk without contacting the systemd user manager.
    /usr/bin/systemctl --user --root=/ is-enabled recall-daemon.service recall-tickets.timer \
        || fail 'Recall services are not enabled.'
    [[ -x $state/profile/bin/recall && -x $state/profile/bin/recall-hotkey ]] \
        || fail 'Missing Recall commands.'
    [[ $(sort "$HOME/services") == $'recall-daemon.service\nrecall-tickets.timer\ntmux.socket' ]] \
        || fail 'Expected each user unit to start once.'
    [[ $(head --lines=1 "$HOME/services") == tmux.socket ]] \
        || fail 'Started services before their sockets.'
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

test_release_upgrade() {
    [[ $platform == ubuntu-26.04 ]] || return 0
    local source=/etc/apt/sources.list.d/docker.sources
    cp "$source" "$HOME/current.sources" || exit 1

    echo '# local changes' >>"$source" || exit 1
    expect_failure "Review $source" "$apply"

    sed 's/^Suites: resolute$/Suites: noble/' "$HOME/current.sources" >"$source" || exit 1
    grep --quiet '^Suites: noble$' "$source" || fail 'Cannot prepare the previous release.'
    "$apply" || fail 'Cannot update the Docker repository after a release upgrade.'
    cmp "$source" "$HOME/current.sources" || fail 'Docker still uses the previous release.'
    expect_actions 'nix build' 'first install' 'second install'
}

test_repeated_apply() {
    : >"$HOME/host-log" || fail 'Cannot reset the host log.'

    TMUX=pane "$apply" || fail 'Cannot repeat apply inside tmux.'
    if grep --quiet --line-regexp systemctl "$HOME/host-log"; then
        fail 'Restarted healthy system services.'
    fi

    unlink "$HOME/enabled-docker.service" || fail 'Cannot simulate service drift.'
    "$apply" || fail 'Cannot repair a disabled service.'
    [[ -e $HOME/enabled-docker.service ]] || fail 'Docker service was not repaired.'
    expect_actions 'nix build' 'first install' 'second install' \
        'nix build' 'first install' 'second install'

    mkdir "$HOME/other" || exit 1
    touch "$HOME/other/flake.nix" || exit 1
    (cd "$HOME/other" && expect_failure 'Run Workbench in /repo' "$apply") || exit 1
}

test_generation_change() {
    local output
    export candidate="${changed:?}"
    : >"$HOME/host-log" || exit 1

    FAIL_HOOK=second expect_failure 'The second clean hook failed' "$apply"
    [[ $state/profile -ef $bundle ]] || fail 'Switched profiles after failed cleanup.'
    expect_actions ''

    touch "$HOME/active-tmux.service" || exit 1
    output=$("$apply" 2>&1) || fail "Cannot apply the next generation: $output"
    expect_actions 'second clean' 'nix build' 'first install' 'third install'
    [[ $output == *'systemctl --user restart tmux.service'* ]] \
        || fail 'Did not report the changed service.'
    [[ ! -s $HOME/host-log ]] || fail 'Used sudo for satisfied requirements.'
    [[ -d $HOME/projects/changed ]] || fail 'Ignored the incoming generation.'
    [[ ! -e $HOME/active-recall-daemon.service ]] || fail 'Left the old daemon running.'
    [[ ! -L $HOME/.config/systemd/user/recall-daemon.service ]] || fail 'Left a unit linked.'
    [[ -e $HOME/enabled-docker.service ]] || fail 'Disabled a shared system service.'
    [[ $(wc --lines <"$HOME/services") == 3 ]] || fail 'Restarted a running unit.'

    output=$("$apply" 2>&1) || fail "Cannot repeat apply: $output"
    [[ $output != *"--user restart"* ]] || fail 'Reported unchanged units.'
    expect_actions 'nix build' 'first install' 'third install'
}

test_tmux_plugins() {
    local keys
    trap 'tmux kill-server' EXIT
    tmux new-session -d -s test || fail 'Cannot start tmux.'

    # Wait for a plugin binding without depending on a particular plugin or key.
    for _ in {1..50}; do
        keys=$(tmux list-keys) || fail 'Cannot list the tmux key bindings.'
        [[ $keys != *"$WORKBENCH/share/tmux-plugins/"* ]] || return 0
        sleep 0.2
    done
    fail 'No tmux plugin binding was loaded.'
}

test_desktop_login() (
    generator=/usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator
    settings=$(XDG_DATA_DIRS=/usr/share/gnome:/usr/share "$generator") \
        || fail 'Cannot generate the desktop environment.'
    while IFS= read -r setting; do
        case $setting in
            PATH=*) export PATH="${setting#*=}" ;;
            TERMINFO_DIRS=*) export TERMINFO_DIRS="${setting#*=}" ;;
            WORKBENCH=*) export WORKBENCH="${setting#*=}" ;;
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

    test_tmux_plugins
)

test_uninstall() {
    TMUX=pane expect_failure 'outside tmux' "$uninstall"
    FAIL_HOOK=third expect_failure 'The third clean hook failed' "$uninstall"
    [[ -L $state/profile && -L $HOME/.config/nvim/init.lua ]] \
        || fail 'Continued after a failed hook.'
    expect_actions ''

    "$uninstall" || fail 'Cannot uninstall Workbench.'
    expect_actions 'third clean' 'first clean'

    [[ ! -L $HOME/.config/environment.d/99-workbench.conf ]] || fail 'Left desktop settings linked.'
    [[ ! -e $state ]] || fail 'Left Workbench state behind.'
    [[ ! -L $HOME/.config/nvim/init.lua ]] || fail 'Left Neovim linked.'
    [[ -d $HOME/projects/example ]] || fail 'Missing project directory after uninstall.'

    # An interrupted removal can leave the profile link without its generation.
    mkdir "$state" || exit 1
    ln --symbolic profile-1-link "$state/profile" || fail 'Cannot simulate interrupted removal.'
    "$uninstall" || fail 'Cannot resume uninstall.'
    [[ ! -e $state ]] || fail 'Left a dangling profile.'

    "$uninstall" || fail 'Cannot repeat uninstall.'
    [[ $(<"$user_git") == before ]] || fail 'Lost the original Git config.'
}

prepare_home
test_bootstrap
test_host_conflicts
test_apply_recovery
test_ubuntu_settings
test_release_upgrade
test_repeated_apply
test_generation_change
test_desktop_login || exit 1
test_uninstall

echo 'Ubuntu lifecycle and failure recovery passed.'
