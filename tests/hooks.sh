#!/usr/bin/env bash

source tests/common.sh || exit 1
require_tools cat chmod env find grep ln mkdir mktemp rm sort timeout

root=$(mktemp --directory) || fail 'Cannot create the test directory.'
trap 'rm --recursive --force -- "$root"' EXIT

# Run these tests with nix flake check. AI tools on the host PATH change their results.
# Each test runs a real lifecycle.sh and dispatcher with stand-ins for external commands.
run_test() {
    local group hooks
    tmp="$root/$1"

    export HOME="$tmp/home" log="$tmp/log"
    export XDG_CONFIG_HOME="$HOME/.config" XDG_CACHE_HOME="$HOME/.cache"
    export XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
    state="$XDG_STATE_HOME/workbench"
    profile="$state/profile"
    bin="$HOME/.local/bin"
    stubs="$tmp/stubs"
    hooks="$profile/share/workbench/lifecycle"
    mkdir --parents "$hooks" "$bin" "$stubs" || fail 'Cannot create the test profile.'
    : >"$log" || fail 'Cannot create the action log.'

    local path
    : >"$hooks/../order" || fail 'Cannot reset hook order.'
    for path in "${@:2}"; do
        group=${path##*/}
        write_command "$hooks/$group" <<HOOK
source "$PWD/lifecycle/common.sh"
if [[ $path == ai/* ]]; then
    source "$PWD/packages/ai/common.sh"
fi
source "$PWD/packages/$path/lifecycle.sh"
"\$1"
HOOK
        echo "$group" >>"$hooks/../order" || fail 'Cannot set hook order.'
    done
    source lifecycle/hooks.sh || exit 1
    exec 9<"$state" || fail 'Cannot open the test state.'

    echo "Running $1"
    (PATH="$stubs:$PATH" "$1") || fail "$1 failed."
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
    write_command "$stubs/recall-install" <<<"echo install >>\"$log\""
    write_command "$stubs/recall-uninstall" <<<"echo uninstall >>\"$log\""

    run_hooks install
    mkdir "$XDG_STATE_HOME/recall" || fail 'Cannot create the Recall state.'
    ln --symbolic /nonexistent "$XDG_STATE_HOME/recall/profile" || fail 'Cannot link Recall.'
    run_hooks update
    run_hooks clean
    expect_log install install uninstall

    # The remaining profile now stands for an independent installation.
    run_hooks install
    run_hooks clean
    [[ ! -s $log ]] || fail 'Changed an independent Recall installation.'
}

test_neovim() {
    local data="$XDG_DATA_HOME/nvim" path
    local plugins="$data/site/pack/core/opt"
    local kept=("$plugins/user" "$data/site/parser/user.so" "$data/mason/packages/shfmt"
        "$data/harpoon" "$XDG_STATE_HOME/nvim/undo" "$data/mason/packages/on-demand")
    local managed=("$plugins/managed" "$data/site/parser/managed.so" "$data/mason/packages/stylua"
        "$data/mason/bin/stylua")

    for path in "${kept[@]:0:5}"; do
        mkdir --parents "$path" || fail "Cannot create $path."
        touch "$path/data" || fail "Cannot write to $path."
    done
    write_command "$stubs/nvim" <<NVIM
[[ -z \$FAIL_EDITOR ]] || exit 1
echo "\$WORKBENCH_SYNC \$*" | grep --only-matching '^[a-z]*\|vim.pack.update\|Mason.*Sync' >>"$log"
mkdir --parents "$data/mason/bin" "${managed[0]}" "${managed[1]}" "${managed[2]}"
ln --symbolic --force "${managed[2]}/stylua" "${managed[3]}"
touch "${managed[2]}/stylua"
[[ -z \$MASON_TOOLS ]] || printf 'stylua\nshfmt\n' >>"\$MASON_TOOLS"
NVIM

    FAIL_EDITOR=1 expect_failure 'Neovim setup failed' run_hooks update
    run_hooks update
    expect_log install MasonToolsInstallSync
    mkdir "$data/mason/packages/on-demand" || fail 'Cannot install an on-demand tool.'
    run_hooks update
    expect_log update vim.pack.update update MasonToolsUpdateSync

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
echo install >>"$log"
INSTALL
    write_command "$TPM/bin/update_plugins" <<<"echo \"\$REPORT\"; echo update >>'$log'"

    TMUX=user run_hooks install
    REPORT='"one" update success' run_hooks update
    expect_log install install update
    REPORT='"one" update fail' expect_failure 'could not update tmux plugins' run_hooks update

    run_hooks clean
    run_hooks clean
    [[ ! -e $XDG_DATA_HOME/workbench ]] || fail 'Left tmux plugins behind.'
    [[ -d $XDG_DATA_HOME/tmux/plugins ]] || fail 'Removed independent tmux plugins.'
}

test_remove_group() {
    local next="$tmp/next" directory="$profile/share/workbench/lifecycle"
    mkdir --parents "$next/share/workbench/lifecycle" || fail 'Cannot create the new generation.'
    write_command "$directory/keep" <<<"exit 1"
    write_command "$directory/remove" <<'HOOK'
[[ $1 == clean ]] || exit 1
echo removed >>"$log"
HOOK
    ln --symbolic "$directory/keep" "$next/share/workbench/lifecycle/keep" \
        || fail 'Cannot retain hook.'
    printf 'keep\nremove\n' >"$directory/../order" || fail 'Cannot write hook order.'

    mkdir --parents "$state/records/"{keep,remove} || fail 'Cannot prepare hook state.'
    run_hooks clean "$next"
    expect_log removed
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
    "set default-web-browser chromium_chromium.desktop") echo default >>"$log" ;;
    "get default-web-browser") echo "${BROWSER_ID:-chromium_chromium.desktop}" ;;
    *) exit 1 ;;
esac
XDG

    export WAYLAND_DISPLAY=wayland-0 DEFAULT_BROWSER=true
    run_hooks install
    expect_log install default
    DEFAULT_BROWSER=false run_hooks update
    expect_log
    BROWSER_ID=other.desktop expect_failure 'Chromium is not the default' run_hooks update
    expect_log default
    WAYLAND_DISPLAY='' DISPLAY='' run_hooks install
    expect_log
}

run_test test_chromium chromium
run_test test_remove_group
run_test test_ai_tools ai/codex ai/claude ai/copilot
run_test test_independent_ai_tools ai/codex ai/claude ai/copilot
run_test test_recall recall
run_test test_neovim neovim
run_test test_neovim_without_user_data neovim
run_test test_tmux tmux
