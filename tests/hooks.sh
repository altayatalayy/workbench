#!/usr/bin/env bash

source tests/common.sh || exit 1
require_tools cat chmod direnv env find git jq ln mkdir mktemp rm sort stow timeout

root=$(mktemp --directory) || fail 'Cannot create the test directory.'
trap 'rm --recursive --force -- "$root"' EXIT

# Run these tests with nix flake check. AI tools on the host PATH change their results.
# Each test runs a real hook.sh and dispatcher with stand-ins for external commands.
run_test() {
    local profile=${2:?Missing test profile}
    tmp="$root/$1"

    export HOME="$tmp/home" log="$tmp/log"
    export XDG_CONFIG_HOME="$HOME/.config" XDG_CACHE_HOME="$HOME/.cache"
    export XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
    state="$XDG_STATE_HOME/workbench"
    bin="$HOME/.local/bin"
    stubs="$tmp/stubs"
    mkdir --parents "$state" "$bin" "$stubs" || fail 'Cannot create the test home.'
    : >"$log" || fail 'Cannot create the action log.'

    export state profile
    exec 9<"$state" || fail 'Cannot open the test state.'

    echo "Running $1"
    (PATH="$stubs:$PATH" "$1") || fail "$1 failed."
}

run_hooks() {
    "$profile/share/workbench/hooks" "$@" || exit 1
}

write_command() {
    { echo "#!$BASH" && cat; } >"$1" || fail "Cannot write $1."
    chmod +x "$1" || fail "Cannot make $1 executable."
}

expect_log() {
    local expected actual

    expected=$(printf '%s\n' "$@")
    actual=$(<"$log") || fail 'Cannot read the action log.'
    [[ $actual == "$expected" ]] || fail "Expected: $expected. Got: $actual"
    : >"$log" || fail 'Cannot reset the action log.'
}

test_ai_tools() {
    write_command "$stubs/copilot" </dev/null
    write_command "$stubs/curl" <<'CURL'
[[ -z $OFFLINE && ${!#} == https://* ]] || exit 1
cat tests/fixtures/vendor.sh
CURL

    OFFLINE=1 expect_failure 'Cannot download the codex installer' run_hooks install
    expect_log
    FAIL_INSTALLER=claude expect_failure 'The claude installer failed' run_hooks install
    expect_log 'codex install' 'claude install'

    # An interrupted download can leave a broken command behind.
    write_command "$bin/claude" <<<'exit 1'
    run_hooks install
    run_hooks install
    expect_log 'claude install'
    [[ ! -e $bin/copilot ]] || fail 'Replaced an existing command.'
}

test_recall() {
    write_command "$stubs/sudo" <<'SUDO'
[[ $1 == */setcap && $2 == cap_sys_ptrace+ep ]] || exit 1
echo capability >>"$log"
touch "$3.cap"
SUDO
    write_command "$stubs/setcap" <<'SETCAP'
[[ $1 == -v && -f ${3%/*}/staged.cap && -z $LOST_CAP ]]
SETCAP
    write_command "$stubs/gjs" <<'GJS'
[[ -f $1 && $3 == "$WORKBENCH_RECORDS/extension" ]] || exit 1
echo "$2" >>"$log"
GJS

    run_hooks install
    run_hooks install
    expect_log capability install install
    LOST_CAP=1 expect_failure 'Missing Recall hotkey capability' run_hooks install
    run_hooks install
    run_hooks clean
    expect_log capability install uninstall
}

test_neovim() {
    local site="$XDG_DATA_HOME/nvim/site"
    local plugins="$site/pack/core/opt"

    mkdir --parents "$plugins/user" || fail 'Cannot create Neovim data.'
    write_command "$stubs/nvim" <<NVIM
[[ \$WORKBENCH_SYNC == 1 && ! -e "$plugins/partial" ]] || exit 1
[[ -d "$plugins/new" ]] || echo download >>"\$log"
mkdir --parents "$plugins/new"
if [[ -n \$FAIL_EDITOR ]]; then
    mkdir "$plugins/partial"
    [[ \$FAIL_EDITOR != kill ]] || kill -KILL "\$PPID"
    exit 1
fi
NVIM

    FAIL_EDITOR=1 expect_failure 'Neovim setup failed' run_hooks install
    [[ ! -e $plugins/partial && ! -e $plugins/new ]] || fail 'Kept an unfinished download.'
    mkdir --parents "$site/queries/user" || fail 'Cannot create a query directory.'
    FAIL_EDITOR='kill' expect_failure 'hook failed' run_hooks install
    [[ -d $plugins/partial ]] || fail 'Expected an interrupted download.'
    run_hooks install
    expect_log download download download

    mkdir "$site/queries/later" || fail 'Cannot create a query directory.'
    run_hooks install
    expect_log
    FAIL_EDITOR='kill' expect_failure 'hook failed' run_hooks install
    run_hooks clean
    [[ ! -e $plugins/partial ]] || fail 'Cleanup kept an interrupted download.'
    [[ -d $plugins/user && -d $plugins/new && -d $site/queries/user && -d $site/queries/later ]] \
        || fail 'Removed a complete download or a user file.'
}

test_lock() {
    write_command "$stubs/nvim" <<'NVIM'
[[ ! -e /proc/$$/fd/9 ]]
NVIM
    run_hooks install
}

test_chromium() {
    write_command "$stubs/xdg-settings" <<'XDG'
case "$*" in
    "set default-web-browser chromium_chromium.desktop")
        echo default >>"$log"
        echo chromium_chromium.desktop >"$HOME/browser"
        ;;
    "get default-web-browser") echo "${BROWSER_ID:-$(<"$HOME/browser")}" ;;
    *) exit 1 ;;
esac
XDG

    export WAYLAND_DISPLAY=wayland-0
    echo other.desktop >"$HOME/browser" || exit 1
    run_hooks install
    run_hooks install
    expect_log default
    BROWSER_ID=other.desktop expect_failure 'Chromium is not the default' run_hooks install
    expect_log default
    WAYLAND_DISPLAY='' DISPLAY='' run_hooks install
    expect_log
}

test_direnv_trust() {
    local trusted="$HOME/client projects/team" other="$HOME/client projects/team-old" path
    for path in "$trusted" "$other"; do
        mkdir --parents "$path" || fail 'Cannot create a project.'
        echo 'export TRUST_TEST=yes' >"$path/.envrc" || fail 'Cannot create an .envrc.'
    done

    run_hooks install
    run_hooks install
    # shellcheck disable=SC2016
    direnv exec "$trusted" bash -c '[[ $TRUST_TEST == yes ]]' || fail 'Trusted project blocked.'
    ! direnv exec "$other" true || fail 'Trusted a sibling with a similar name.'

    run_hooks clean
    ! direnv exec "$trusted" true || fail 'Trust persisted after uninstall.'
}

test_repositories() {
    local repos="$HOME/client projects/repos" upstream="$tmp/team" first second
    local old="$repos/old.git" worktree="$HOME/task"
    local -a commit=(git -C "$upstream/old.git" commit --quiet --allow-empty --message)

    export WORKBENCH="$tmp/profile"
    git config --global user.name Example || exit 1
    git config --global user.email user@example.com || exit 1
    git config --global init.defaultBranch main || exit 1
    git config --global "url.file://$upstream/.insteadOf" https://example.com/team/ || exit 1
    git init --quiet "$upstream/old.git" || fail 'Cannot create old.git.'
    "${commit[@]}" first || fail 'Cannot commit to old.git.'
    mkdir --parents "$repos" || fail 'Cannot create the repository folder.'

    # A plain bare clone has no origin/ branches. Work in its worktrees must survive.
    git clone --quiet --bare "$upstream/old.git" "$old" || fail 'Cannot clone old.git.'
    git --git-dir="$old" worktree add --quiet -b task "$worktree" || fail 'Cannot add a worktree.'
    touch "$worktree/draft" || fail 'Cannot create a draft.'
    first=$(git --git-dir="$old" rev-parse main) || exit 1
    "${commit[@]}" second || fail 'Cannot update old.git.'

    expect_failure 'repositories: client projects/repos/new.git' run_hooks install
    second=$(git -C "$upstream/old.git" rev-parse HEAD) || exit 1
    [[ $(git -C "$worktree" rev-parse origin/HEAD) == "$second" ]] \
        || fail 'Missing the origin/ branches.'
    [[ $(git -C "$worktree" rev-parse main) == "$first" ]] || fail 'Changed a local branch.'
    [[ $(git -C "$worktree" config get remote.origin.url) == https://example.com/team/old.git ]] \
        || fail 'Kept the previous URL.'
    [[ $(git -C "$worktree" status --porcelain) == '?? draft' ]] || fail 'Changed a worktree.'

    git clone --quiet "$upstream/old.git" "$upstream/new.git" || fail 'Cannot create new.git.'
    run_hooks install
    git --git-dir="$repos/new.git" rev-parse --quiet --verify origin/main >/dev/null \
        || fail 'Did not retry the failed clone.'

    rm --recursive --force -- "$repos/new.git" || exit 1
    git clone --quiet "$upstream/new.git" "$repos/new.git" || fail 'Cannot clone new.git.'
    expect_failure 'not a bare repository' run_hooks install
}

run_test test_chromium "${chromium:?}"
run_test test_ai_tools "${ai:?}"
run_test test_recall "${recall:?}"
run_test test_neovim "${neovim:?}"
run_test test_lock "${neovim:?}"
run_test test_direnv_trust "${trust:?}"
run_test test_repositories "${repositories:?}"
