#!/usr/bin/env bash

source tests/common.sh || exit 1
if [[ ! -f /.dockerenv || $HOME != /tmp/workbench-test ]]; then
    fail 'Use bash tests/container.sh online to run this test in Docker.'
fi
: "${bundle:?}" "${install:?}" "${update:?}" "${uninstall:?}"

bin="$HOME/bin"
local_bin="$HOME/.local/bin"
data="$HOME/.local/share"
state="$HOME/.local/state/workbench"

prepare_home() {
    local tool

    mkdir --parents "$bin" "$HOME/.codex" "$HOME/.claude" "$data/nvim/harpoon" \
        || fail 'Cannot create the test home.'
    echo private >"$HOME/.codex/auth.json" || fail 'Cannot create Codex credentials.'
    echo private >"$data/nvim/harpoon/marks" || fail 'Cannot create Neovim data.'
    ln --symbolic "$bundle" "$HOME/profile" || fail 'Cannot link the bundle.'

    # Expose only the commands that must come from the host.
    for tool in nix nix-env sudo apt-config; do
        install "tests/fixtures/$tool.sh" "$bin/$tool" || fail "Cannot prepare $tool."
    done
    ln --symbolic /bin/true "$bin/snap" || fail 'Cannot simulate an installed Chromium Snap.'
    ln --symbolic /bin/true "$bin/systemctl" || fail 'Cannot simulate systemd.'
    for tool in apt-get dpkg-query; do
        ln --symbolic "/usr/bin/$tool" "$bin/$tool" || fail "Cannot link $tool."
    done
}

run_workbench() {
    local mason_log="$HOME/.local/state/nvim/mason.log"

    echo "Running ${1##*/}"
    if ! PATH="$bin" "$1"; then
        [[ ! -e $mason_log ]] || cat "$mason_log"
        fail "${1##*/} failed."
    fi
}

list_installations() {
    find "$data/workbench/tmux-plugins" "$data/nvim/site/pack/core/opt" "$data/nvim/site/parser" \
        "$data/nvim/mason/packages" "$local_bin" -mindepth 1 -maxdepth 1 | sort
}

check_installations() {
    local tool file

    for tool in codex claude copilot; do
        "$local_bin/$tool" --version || fail "Cannot run $tool."
    done
    [[ -x $local_bin/recall-hotkey && -x $local_bin/recall ]] || fail 'Missing Recall.'
    for file in .profile .bashrc .zshrc; do
        [[ ! -e $HOME/$file ]] || fail "An installer created $file."
    done
}

test_editor() {
    local project="$HOME/project"

    # Verify the fallback exists before testing project precedence.
    [[ -x $data/nvim/mason/bin/stylua ]] || fail 'Missing Mason fallback.'
    mkdir --parents "$project" || fail 'Cannot create a project.'
    ln --symbolic /bin/true "$project/stylua" || fail 'Cannot create a project tool.'
    timeout 60 env PATH="$project:$bundle/bin" nvim --headless \
        '+lua assert(vim.fn.exepath("stylua") == vim.env.HOME .. "/project/stylua")' \
        '+lua assert(vim.fn.exepath("shfmt"):find("/mason/bin/shfmt", 1, true))' \
        '+lua assert(#vim.pack.get() > 0)' \
        '+if !empty(v:errmsg) | cquit 1 | endif' +qa || fail 'Editor startup or PATH check failed.'
}

test_tmux() (
    export PATH="$bundle/bin" WORKBENCH="$state/profile"
    trap 'tmux kill-server' EXIT
    tmux new-session -d -s test || fail 'Cannot start tmux.'

    # Wait for a plugin binding without depending on a particular plugin or key.
    for _ in {1..50}; do
        keys=$(tmux list-keys) || fail 'Cannot list the tmux key bindings.'
        [[ $keys != *"$data/workbench/tmux-plugins/"* ]] || return 0
        "$sleep" 0.2
    done
    fail 'No tmux plugin binding was loaded.'
)

test_uninstall() {
    local path

    mkdir "$data/nvim/mason/packages/on-demand" || fail 'Cannot add an on-demand tool.'
    run_workbench "$uninstall"
    run_workbench "$uninstall"

    for path in "$data/workbench" "$data/nvim/site" "$data/nvim/mason/packages/stylua" \
        "$data/nvim/mason/bin/stylua" "$HOME/.cache/nvim/luac" \
        "$data/claude" "$HOME/.codex/packages/standalone" \
        "$HOME/.local/state/recall/profile" "$state/profile" "$HOME/.config/nvim/init.lua"; do
        [[ ! -e $path && ! -L $path ]] || fail "Left $path behind."
    done
    [[ -z $(find "$local_bin" -mindepth 1) ]] || fail 'Left commands in ~/.local/bin.'

    for path in "$HOME/.codex/auth.json" "$data/nvim/harpoon/marks"; do
        [[ $(<"$path") == private ]] || fail "Changed $path."
    done
    [[ -d $data/nvim/mason/packages/on-demand ]] || fail 'Removed an on-demand Mason tool.'
}

sleep=$(command -v sleep) || fail 'Cannot find sleep.'
prepare_home

run_workbench "$install"
check_installations
before=$(list_installations) || fail 'Cannot list the installations.'
run_workbench "$install"
after=$(list_installations) || fail 'Cannot list the installations.'
[[ $before == "$after" ]] || fail 'Repeated installation changed the installed tools.'

test_editor
test_tmux || exit 1
run_workbench "$update"
check_installations
test_uninstall

echo 'Online lifecycle passed.'
