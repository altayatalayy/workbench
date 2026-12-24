#!/usr/bin/env bash
set -Eeo pipefail
cd "$(dirname "$(realpath "$0")")/.."
source tests/common.sh
checkout="$PWD"
# shellcheck source=vm/setup.sh
source /vm/setup.sh
data="$HOME/.local/share"
extension="$data/gnome-shell/extensions/recall-focus@recall.local"

# systemctl succeeds when any of several units is active, so check them one at a time.
expect_units() {
    local expected=$1 unit status
    for unit in "${@:2}"; do
        status=$(systemctl --user is-active "$unit") || true
        [[ $status == "$expected" ]] || fail "Expected $unit to be $expected, not $status."
    done
}

test_bootstrap() {
    local destination="$HOME/my dotfiles"
    local PATH="$generation/initial/bin:$PATH"
    expect_failure 'Usage:' bash "$checkout/bootstrap.sh" desktop
    expect_failure 'Usage:' bash "$checkout/bootstrap.sh" invalid "$destination"

    # Use this checkout's template instead of the published GitHub revision.
    mkdir "$HOME/templates"
    cp --recursive --no-preserve=mode "$checkout/templates/desktop" "$HOME/templates/"
    cat >"$HOME/templates/flake.nix" <<'NIX'
{
  outputs = { self }: {
    templates.desktop = { path = ./desktop; description = "Desktop"; };
  };
}
NIX
    sed "s|github:altayatalayy/workbench#|path:$HOME/templates#|" "$checkout/bootstrap.sh" \
        | bash -s -- desktop "$destination"
    git -C "$destination" ls-files --error-unmatch flake.nix user.nix
    [[ $(git -C "$destination" branch --show-current) == main ]]
    grep --fixed-strings "platform = \"${platform:?}\"" "$destination/user.nix"
    echo custom >"$destination/user.nix"
    expect_failure 'already exists' bash "$checkout/bootstrap.sh" full "$destination"
    [[ $(<"$destination/user.nix") == custom ]]
}

test_editor() {
    [[ -L $HOME/.config/nvim/init.lua ]]
    local project="$HOME/project"

    mkdir --parents "$project" || fail 'Cannot create a project.'
    ln --symbolic /bin/true "$project/stylua" || fail 'Cannot create a project tool.'
    timeout 60 env PATH="$project:$profile/bin" nvim --headless \
        '+lua assert(vim.fn.exepath("stylua") == vim.env.HOME .. "/project/stylua")' \
        "+lua assert(vim.fn.exepath('shfmt') == '$profile/bin/shfmt')" \
        '+lua assert(#vim.pack.get() > 0)' \
        '+if !empty(v:errmsg) | cquit 1 | endif' +qa || fail 'Editor startup or PATH check failed.'
}

test_desktop_login() (
    local generator settings setting tool term entry font
    export FONTCONFIG_FILE="$generation/fonts.conf"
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

    [[ :$XDG_DATA_DIRS: == *:/usr/share/gnome:* ]] || fail 'Lost existing XDG data directories.'
    for tool in alacritty ssh curl xz gpg; do
        [[ $(command -v "$tool") == "$profile/bin/$tool" ]] || fail "Missing $tool."
    done
    ssh -G -T -F /dev/null localhost >/dev/null || fail 'Cannot load SSH configuration.'
    for term in alacritty tmux-256color; do
        entry=$(/usr/bin/infocmp "$term") || fail "Cannot look up $term."
        [[ $entry == *"$profile/share/terminfo/"* ]] || fail "Wrong terminfo for $term."
    done

    /usr/bin/python3 "$checkout/tests/desktop.py" || fail 'Cannot discover Alacritty and its icon.'

    font=$("${generation:?}/bin/fc-match" --format='%{file}' 'Hack Nerd Font') \
        || fail 'Font lookup failed.'
    [[ $font == "$profile/share/fonts/"* ]] || fail "Unexpected font match: $font."
)

test_conflicts() {
    local report tmux="$generation/initial/bin/tmux"
    expect_failure 'Usage: nix run .#apply' "$apply" --dry-run
    "$tmux" -f /dev/null new-session -d
    expect_failure 'tmux server runs outside systemd' "$check"
    "$tmux" kill-server

    mkdir -p "$HOME/.local/state/recall" "$HOME/.codex" "$data/nvim/harpoon"
    echo private >"$HOME/.codex/auth.json"
    echo private >"$data/nvim/harpoon/marks"
    if [[ ${mode:?} == full ]]; then
        ln -s independent "$HOME/.local/state/recall/profile"
    fi
    touch "$HOME/.zshenv"
    if report=$("$check" 2>&1); then
        fail 'Preflight accepted known conflicts.'
    fi
    [[ $report == *'.zshenv'* && ! -e $state ]] \
        || fail "Incomplete preflight: $report"
    unlink "$HOME/.zshenv"
    if [[ $mode == full ]]; then
        [[ $report == *'standalone Recall'* ]]
        expect_failure 'standalone Recall' "$apply"
        unlink "$HOME/.local/state/recall/profile"
    fi
    "$check"
}

test_install() {
    local unit
    apt-config dump >settings
    grep -Fx 'APT::Periodic::Unattended-Upgrade "1";' settings
    grep -Fx 'APT::Periodic::Update-Package-Lists "1";' settings
    grep -Fx 'Unattended-Upgrade::Automatic-Reboot "false";' settings
    for unit in apt-daily.timer apt-daily-upgrade.timer unattended-upgrades.service; do
        systemctl is-enabled "$unit"
        systemctl is-active "$unit"
    done
    [[ -x $profile/bin/gh ]]

    mkdir "$HOME/other"
    touch "$HOME/other/flake.nix"
    (cd "$HOME/other" && expect_failure "Run Workbench in $HOME/config" "$apply")
}

test_vendors() {
    local unit tool
    snap list chromium
    for unit in docker.service containerd.service netbird.service; do
        systemctl is-enabled "$unit"
        systemctl is-active "$unit"
    done
    id -nG ubuntu | grep -w docker
    [[ -L /run/opengl-driver ]]
    for tool in claude codex copilot; do
        "$HOME/.local/bin/$tool" --version
    done
    for tool in .profile .bashrc; do
        cmp "$HOME/$tool" "/etc/skel/$tool" || fail "An installer changed $tool."
    done
}

list_downloads() {
    find "$data/nvim/site/pack/core/opt" "$data/nvim/site/parser" "$HOME/.local/bin" \
        -mindepth 1 -maxdepth 1 | sort
}

test_retry() {
    local repository=/etc/apt/sources.list.d/docker.sources downloads
    if [[ $mode == full ]]; then
        downloads=$(list_downloads)
        cp "$repository" original.sources
        echo '# local changes' | sudo tee --append "$repository"
        expect_failure "Review $repository" "$apply"
        if [[ $platform == ubuntu-26.04 ]]; then
            # A pristine source from before an Ubuntu upgrade is safe to replace.
            sed 's/^Suites: resolute$/Suites: noble/' original.sources | sudo tee "$repository"
        else
            sudo cp original.sources "$repository"
        fi
        sudo systemctl disable docker.service
    fi
    FAIL_HOOK=second expect_failure 'The second install hook failed' "$apply"
    [[ -L $profile && -L $HOME/.zshenv ]]
    "$apply"
    if [[ $mode == full ]]; then
        cmp "$repository" original.sources
        systemctl is-enabled docker.service
        [[ $(list_downloads) == "$downloads" ]] || fail 'Repeated apply changed the downloads.'
    fi
    "$check"
}

test_reboot() {
    local keys
    expect_units active tmux.socket kept.service departing.service workbench-backup.timer
    [[ $mode != full || -L /run/opengl-driver ]]
    "$profile/bin/tmux" new-session -d -s smoke
    expect_units active tmux.service
    # The server may still be loading plugin bindings when the session opens.
    for _ in {1..50}; do
        keys=$("$profile/bin/tmux" list-keys)
        [[ $keys != *"$profile/share/tmux-plugins/"* ]] || return 0
        sleep 0.2
    done
    fail 'No tmux plugin bindings were loaded.'
}

# Recall's own VM tests cover GNOME and the hotkey.
test_recall() {
    local shell
    case $platform in
        ubuntu-20.04) shell=3.36 ;;
        ubuntu-22.04) shell=42 ;;
        ubuntu-24.04) shell=46 ;;
        ubuntu-26.04) shell=50 ;;
    esac
    grep --fixed-strings "\"$shell\"" "$extension/metadata.json" \
        || fail "Recall Focus does not support GNOME Shell $shell."
    /usr/sbin/getcap "$state/records/recall/recall-hotkey" | grep cap_sys_ptrace

    expect_units active recall-daemon.service recall-tickets.timer
    # The daemon saves each host every 30 seconds.
    for _ in {1..60}; do
        ! "$profile/bin/recall" list | grep --word-regexp smoke || return 0
        sleep 1
    done
    fail 'Recall did not save the tmux session.'
}

test_backup() {
    local history="$data/zsh/history-test" name=workbench-backup.service
    [[ ! -e $HOME/workbench-backups ]] || fail 'Backed up before the first scheduled run.'
    mkdir --parents "${history%/*}"
    echo before >"$history"
    systemctl --user start "$name"

    echo after >"$history"
    "$profile/bin/workbench-backup" restore zsh <<<''
    [[ $(<"$history") == before ]] || fail 'Did not restore the Zsh history.'

    if [[ $mode == full ]]; then
        # Recall keeps running and reads the restored database.
        "$profile/bin/workbench-backup" restore recall <<<''
        expect_units active recall-daemon.service
        test_recall
    fi

    # The unit retries before it reports a failure.
    mv "$HOME/backup.secret" "$HOME/backup.lost"
    ! systemctl --user start "$name" || fail 'Backed up without a password.'
    expect_units activating "$name"
    mv "$HOME/backup.lost" "$HOME/backup.secret"
    systemctl --user stop "$name"
    systemctl --user start "$name"
}

test_update() {
    local pid output
    pid=$(systemctl --user show --property=MainPID --value kept.service)
    : >"$HOME/actions"
    FAIL_HOOK=second expect_failure 'The second clean hook failed' "$apply"
    [[ $profile -ef $generation/initial ]]
    output=$("$apply" 2>&1) || fail "Cannot apply the next generation: $output"
    [[ $output == *'systemctl --user restart kept.service'* ]] \
        || fail "Did not report the changed unit: $output"
    [[ $(systemctl --user show --property=MainPID --value kept.service) == "$pid" ]] \
        || fail 'Restarted a running unit.'
    expect_units inactive departing.service recall-daemon.service recall-tickets.timer
    [[ ! -L $HOME/.config/systemd/user/departing.service ]]
    [[ $(<"$HOME/actions") == $'second clean\nfirst install\nthird install' ]]
    "$profile/bin/tmux" has-session -t smoke
    [[ ! -e $profile/bin/gh && -L $HOME/.zshenv ]]
    [[ -d $HOME/projects/changed ]]
    if [[ $mode == full ]]; then
        # Workbench removes its links and leaves directories in place.
        [[ -d $extension && -z $(find "$extension" -mindepth 1) ]] \
            || fail 'Recall Focus is still installed.'
    fi
}

test_uninstall() {
    TMUX=pane expect_failure 'outside tmux' "$uninstall"
    FAIL_HOOK=third expect_failure 'The third clean hook failed' "$uninstall"
    : >"$HOME/actions"
    "$uninstall"
    [[ $(<"$HOME/actions") == $'third clean\nfirst clean' ]]
    expect_units inactive kept.service tmux.socket tmux.service

    # An interrupted removal can leave the profile link without its generation.
    mkdir "$state"
    ln -s profile-1-link "$profile"
    "$uninstall"
    if [[ $mode == full ]]; then
        systemctl is-active docker.service
        snap list chromium
        [[ -x $HOME/.local/bin/codex && -s $data/recall/recall.db ]]
    fi
    [[ -d $HOME/projects/example && -f $HOME/workbench-backups/config && ! -L $HOME/.zshenv ]]
    [[ ! -e $state && ! -L $HOME/.config/nvim/init.lua && ! -L /run/opengl-driver ]]
    [[ ! -e /etc/tmpfiles.d/workbench-graphics.conf ]]
    [[ $(<"$HOME/.codex/auth.json") == private && $(<"$data/nvim/harpoon/marks") == private ]]
}

if [[ ! -f /rebooted ]]; then
    test_bootstrap
    test_conflicts
    echo password >"$HOME/backup.secret"
    expect_failure 'Cannot check fixture/login' "$apply"
    [[ ! -L $profile && ! -e /etc/apt/sources.list.d/docker.sources ]]
    echo token >"$HOME/login.secret"
    "$apply"
    test_install
    if [[ $mode == full ]]; then
        test_vendors
        test_editor
        test_desktop_login
    fi
    test_retry
    request_reboot
    exit 0
fi

test_reboot
[[ $mode != full ]] || test_recall
test_backup
select_generation changed
test_update
test_uninstall
