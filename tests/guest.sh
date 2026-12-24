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
        >"$HOME/bootstrap.sh"
    # nproc reports this value instead of the size of the VM.
    export OMP_NUM_THREADS=5
    bash "$HOME/bootstrap.sh" desktop "$destination"
    bash "$HOME/bootstrap.sh" desktop "$HOME/repeated"
    unset OMP_NUM_THREADS
    [[ $(grep max-jobs "$HOME/.config/nix/nix.conf") == 'max-jobs = 2' ]] \
        || fail 'Bootstrap must enable parallel builds once.'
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
        '+if !empty(v:errmsg) | cquit 1 | endif' +qa || fail 'The editor hides project tools.'
}

test_desktop_login() (
    local generator settings setting tool report term entry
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
    for tool in alacritty curl xz gpg; do
        [[ $(command -v "$tool") == "$profile/bin/$tool" ]] || fail "Missing $tool."
    done
    report=$(ssh -G -T localhost 2>&1 >/dev/null) || fail 'Cannot load the SSH configuration.'
    [[ -z $report ]] || fail "SSH warns about its configuration: $report"
    ping -c 1 127.0.0.1 >/dev/null || fail 'Cannot ping without sudo.'
    for term in alacritty tmux-256color; do
        entry=$(/usr/bin/infocmp "$term") || fail "Cannot look up $term."
        [[ $entry == *"$profile/share/terminfo/"* ]] || fail "Wrong terminfo for $term."
    done

    /usr/bin/python3 "$checkout/tests/desktop.py" || fail 'Cannot discover Alacritty and its icon.'
)

test_conflicts() {
    local command report policy=/etc/apt/apt.conf.d/90workbench
    expect_failure 'Usage: nix run .#apply' "$apply" --dry-run
    expect_failure 'Nothing is installed' "$healthcheck"

    mkdir -p "$HOME/.codex" "$data/nvim/harpoon"
    echo private >"$HOME/.codex/auth.json"
    echo private >"$data/nvim/harpoon/marks"

    # Both commands report every conflict and change nothing.
    touch "$HOME/.zshenv"
    sudo touch "$policy"
    for command in "$check" "$apply"; do
        if report=$("$command" 2>&1); then
            fail 'Accepted known conflicts.'
        fi
        [[ $report == *'.zshenv'* && $report == *"$policy"* && ! -L $profile ]] \
            || fail "Incomplete report: $report"
    done
    unlink "$HOME/.zshenv"
    sudo rm "$policy"
    "$check"
}

test_install() {
    apt-config dump >settings
    grep -Fx 'APT::Periodic::Update-Package-Lists "1";' settings
    grep -Fx 'Unattended-Upgrade::Automatic-Reboot "false";' settings
    [[ -x $profile/bin/gh && -L $HOME/.config/direnv/direnv.toml ]]
    [[ ${mode:?} != full ]] || id -nG ubuntu | grep -w docker

    mkdir "$HOME/other"
    touch "$HOME/other/flake.nix"
    (cd "$HOME/other" && expect_failure "Run Workbench in $HOME/config" "$apply")
}

test_healthcheck() {
    local report
    touch "$HOME/broken"
    systemctl --user stop kept.service
    if report=$("$healthcheck" 2>&1); then
        fail 'Accepted a stopped service.'
    fi
    [[ $report == *'FAILED  kept.service'* && $report == *'Broken fixture.'* ]] \
        || fail "Incomplete healthcheck: $report"

    # Apply starts the service again. A failed healthcheck keeps the installation.
    expect_failure 'not everything works' "$apply"
    [[ -L $profile && -L $HOME/.zshenv ]]
    rm "$HOME/broken"
    "$healthcheck"
}

list_downloads() {
    find "$data/nvim/site/pack/core/opt" "$data/nvim/site/parser" -mindepth 1 -maxdepth 1 | sort
}

test_retry() {
    local repository=/etc/apt/sources.list.d/docker.sources downloads
    if [[ $mode == full ]]; then
        downloads=$(list_downloads)
        cp "$repository" original.sources
        echo '# local changes' | sudo tee --append "$repository"
        expect_failure "Review $repository" "$apply"
        if [[ ${platform:?} == ubuntu-26.04 ]]; then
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
}

test_reboot() {
    local keys
    "$healthcheck"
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

    # The daemon saves each host every 30 seconds.
    for _ in {1..60}; do
        ! "$profile/bin/recall" list | grep --word-regexp smoke || return 0
        sleep 1
    done
    fail 'Recall did not save the tmux session.'
}

test_backup() {
    local history="$data/zsh/history-test" name=workbench-backup.service
    [[ ! -e $HOME/.local/share/workbench/backups ]] \
        || fail 'Backed up before the first scheduled run.'
    mkdir --parents "${history%/*}"
    echo before >"$history"
    systemctl --user start "$name"

    echo after >"$history"
    "$profile/bin/workbench-backup" restore zsh <<<''
    [[ $(<"$history") == before ]] || fail 'Did not restore the Zsh history.'

    if [[ $mode == full ]]; then
        # Recall keeps running and reads the restored database.
        "$profile/bin/workbench-backup" restore recall <<<''
        "$healthcheck"
        test_recall
    fi

    # The unit retries before it reports a failure.
    pkill --full gnome-keyring-daemon
    ! systemctl --user start "$name" || fail 'Backed up without a password.'
    expect_units activating "$name"
    start_keyring
    systemctl --user stop "$name"
    systemctl --user start "$name"
}

test_update() {
    local pid output fixture=/etc/workbench-fixture command
    # A module that leaves the configuration must not stop apply halfway.
    cp "$fixture" original.fixture
    echo edited | sudo tee --append "$fixture"
    for command in "$check" "$apply"; do
        expect_failure "modified file at $fixture" "$command"
    done
    expect_units active departing.service
    sudo cp original.fixture "$fixture"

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
    [[ -d $HOME/projects/changed && ! -L $HOME/.config/direnv/direnv.toml ]]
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
        [[ -s $data/recall/recall.db ]]
    fi
    [[ -d $HOME/projects/example && ! -L $HOME/.zshenv ]]
    [[ -f $HOME/.local/share/workbench/backups/config ]]
    [[ ! -e $state && ! -L $HOME/.config/nvim/init.lua && ! -L /run/opengl-driver ]]
    [[ ! -e /etc/tmpfiles.d/workbench-graphics.conf ]]
    [[ ! -e /etc/apt/apt.conf.d/90workbench ]]
    [[ $(<"$HOME/.codex/auth.json") == private && $(<"$data/nvim/harpoon/marks") == private ]]
}

start_keyring
if [[ ! -f /rebooted ]]; then
    test_bootstrap
    test_conflicts
    expect_failure 'provision keyring/backup' "$apply"
    [[ ! -L $profile && ! -e /etc/apt/sources.list.d/docker.sources ]]
    "$generation/bin/fill-keyring"
    "$apply"
    test_install
    if [[ $mode == full ]]; then
        test_editor
        test_desktop_login
    fi
    test_healthcheck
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
