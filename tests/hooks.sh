#!/usr/bin/env bash

source tests/common.sh || exit 1
require_tools cat chmod env find ln mkdir mktemp rm sort timeout

root=$(mktemp --directory) || fail 'Cannot create the test directory.'
trap 'rm --recursive --force -- "$root"' EXIT

# Run these tests with nix flake check. AI tools on the host PATH change their results.
# Each test runs a real lifecycle.sh and dispatcher with stand-ins for external commands.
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

prepare_vendors() {
    # Each stand-in installer reproduces the layout of its vendor's installer.
    write_command "$stubs/curl" <<'CURL'
case ${!#} in
    *codex*) name=codex target="$HOME/.codex/packages/standalone/current/bin/codex" ;;
    *claude*) name=claude target="$HOME/.local/share/claude/versions/1" ;;
    *copilot*) name=copilot target="$HOME/.local/bin/copilot" ;;
esac
cat <<INSTALLER
echo "$name install" >>"$log"
[ "\$FAIL_INSTALLER" != $name ] || exit 1
mkdir --parents "${target%/*}"
printf '#!%s\necho "$name \$1" >>"$log"\n' "$BASH" >"$target"
chmod +x "$target"
[ $name = copilot ] || ln --symbolic --force "$target" "$HOME/.local/bin/$name"
INSTALLER
CURL
}

test_ai_tools() {
    local file kept=("$HOME/.codex/auth.json" "$HOME/.claude/settings.json" "$HOME/.copilot/config")

    prepare_vendors
    for file in "${kept[@]}"; do
        mkdir --parents "${file%/*}" || fail 'Cannot create user data.'
        echo private >"$file" || fail 'Cannot create user data.'
    done

    FAIL_INSTALLER=claude expect_failure 'The claude installer failed' run_hooks install
    expect_log 'codex install' 'claude install'
    run_hooks install
    run_hooks install
    expect_log 'claude install' 'copilot install'

    run_hooks update
    expect_log 'codex update' 'claude update' 'copilot update'

    mkdir --parents "$XDG_CACHE_HOME/copilot/pkg" || fail 'Cannot create a Copilot update.'
    run_hooks clean codex
    [[ -x $bin/codex && ! -e $bin/claude && ! -e $bin/copilot ]] \
        || fail 'Profile change did not keep only Codex.'
    run_hooks clean
    run_hooks clean
    [[ -z $(find "$bin" -mindepth 1) ]] || fail 'Left an AI command behind.'
    for file in "$HOME/.codex/packages/standalone" "$XDG_DATA_HOME/claude" \
        "$XDG_CACHE_HOME/copilot/pkg"; do
        [[ ! -e $file ]] || fail "Left $file behind."
    done
    for file in "${kept[@]}"; do
        [[ $(<"$file") == private ]] || fail "Changed $file."
    done
}

test_independent_ai_tools() {
    prepare_vendors
    mkdir --parents "$XDG_DATA_HOME/claude/versions" || fail 'Cannot create a Claude install.'
    write_command "$XDG_DATA_HOME/claude/versions/1" </dev/null
    ln --symbolic "$XDG_DATA_HOME/claude/versions/1" "$bin/claude" || fail 'Cannot link Claude.'
    write_command "$stubs/copilot" </dev/null

    run_hooks install
    expect_log 'codex install'
    run_hooks update
    expect_log 'codex update'

    # The user replaces the managed command.
    ln --symbolic --force "$stubs/copilot" "$bin/codex" || fail 'Cannot replace Codex.'
    run_hooks clean
    [[ -x $bin/claude && -L $bin/codex ]] || fail 'Removed an independent AI tool.'
    [[ ! -e $HOME/.codex/packages/standalone ]] || fail 'Left Codex behind.'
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
[[ $1 == --module && -f $2 ]] || exit 1
echo "$3" >>"$log"
GJS

    run_hooks install
    run_hooks update
    expect_log capability install install
    LOST_CAP=1 expect_failure 'Missing Recall hotkey capability' run_hooks update
    run_hooks update
    run_hooks clean
    expect_log capability install uninstall
}

test_neovim() {
    local data="$XDG_DATA_HOME/nvim" path
    local plugins="$data/site/pack/core/opt"
    local kept=("$plugins/user" "$data/site/parser/user.so" "$data/mason/packages/shfmt"
        "$data/harpoon" "$XDG_STATE_HOME/nvim/undo")
    local managed=("$plugins/managed" "$data/site/parser/managed.so" "$data/mason/packages/stylua"
        "$data/mason/bin/stylua")

    for path in "${kept[@]}"; do
        mkdir --parents "$path" || fail "Cannot create $path."
        touch "$path/data" || fail "Cannot write to $path."
    done
    write_command "$stubs/nvim" <<NVIM
[[ -z \$FAIL_EDITOR ]] || exit 1
mkdir --parents "$plugins/managed" "$data/site/parser" || exit 1
touch "$data/site/parser/managed.so" || exit 1
if [[ -n \$MASON_TOOLS ]]; then
    mkdir --parents "$data/mason/bin" "$data/mason/packages/stylua" || exit 1
    touch "$data/mason/packages/stylua/stylua" || exit 1
    ln --symbolic --force ../packages/stylua/stylua "$data/mason/bin/stylua" || exit 1
    printf 'stylua\nshfmt\n' >>"\$MASON_TOOLS"
fi
NVIM

    FAIL_EDITOR=1 expect_failure 'Neovim setup failed' run_hooks update
    run_hooks update
    for path in "${managed[@]}"; do
        [[ -e $path ]] || fail "Setup did not create $path."
    done

    kept+=("$data/mason/packages/on-demand")
    mkdir "$data/mason/packages/on-demand" || fail 'Cannot install an on-demand tool.'
    rm "$data/mason/bin/stylua" || fail 'Cannot simulate a missing tool.'
    run_hooks update
    [[ -f $data/mason/bin/stylua ]] || fail 'Update skipped Mason.'

    run_hooks clean
    run_hooks clean
    for path in "${managed[@]}"; do
        [[ ! -e $path && ! -L $path ]] || fail "Left $path behind."
    done
    for path in "${kept[@]}"; do
        [[ -e $path ]] || fail "Removed $path."
    done
}

test_neovim_without_user_data() {
    local data="$XDG_DATA_HOME/nvim"

    write_command "$stubs/nvim" <<NVIM
mkdir --parents "$data/site/queries/lua" "$data/mason/registries" "$data/mason/packages/stylua"
echo stylua >>"\$MASON_TOOLS"
NVIM
    run_hooks install
    run_hooks clean
    [[ ! -e $data/site && ! -e $data/mason ]] || fail 'Left Neovim installations behind.'
}

test_tmux() {
    local plugins="$XDG_DATA_HOME/workbench/tmux-plugins"

    export TPM="$tmp/tpm" PLUGIN_DIR=workbench/tmux-plugins
    mkdir --parents "$TPM/bin" "$XDG_DATA_HOME/tmux/plugins" || fail 'Cannot prepare TPM.'
    write_command "$stubs/tmux" <<'TMUX'
[[ -z $TMUX && -d $TMUX_TMPDIR ]]
TMUX
    write_command "$TPM/bin/install_plugins" <<INSTALL
mkdir --parents "$plugins/one"
INSTALL
    write_command "$TPM/bin/update_plugins" <<<"echo \"\$REPORT\"; echo update >>'$log'"

    TMUX=user run_hooks install
    [[ -d $plugins/one ]] || fail 'No tmux plugins installed.'
    REPORT='"one" update success' run_hooks update
    expect_log update
    REPORT='"one" update fail' expect_failure 'could not update tmux plugins' run_hooks update

    run_hooks clean
    run_hooks clean
    [[ ! -e $XDG_DATA_HOME/workbench ]] || fail 'Left tmux plugins behind.'
    [[ -d $XDG_DATA_HOME/tmux/plugins ]] || fail 'Removed independent tmux plugins.'
}

test_chromium() {
    write_command "$stubs/snap" <<'SNAP'
[[ $* == "list chromium" && -e $HOME/installed ]]
SNAP
    write_command "$stubs/sudo" <<'SUDO'
[[ $* == "snap install chromium" ]] || exit 1
echo install >>"$log"
touch "$HOME/installed"
SUDO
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
    run_hooks update
    expect_log install default
    profile="${browserOff:?}" run_hooks update
    expect_log
    BROWSER_ID=other.desktop expect_failure 'Chromium is not the default' run_hooks update
    expect_log default
    WAYLAND_DISPLAY='' DISPLAY='' run_hooks install
    expect_log
}

run_test test_chromium "${chromium:?}"
run_test test_ai_tools "${ai:?}"
run_test test_independent_ai_tools "${ai:?}"
run_test test_recall "${recall:?}"
run_test test_neovim "${neovim:?}"
run_test test_neovim_without_user_data "${neovim:?}"
run_test test_tmux "${tmux:?}"
