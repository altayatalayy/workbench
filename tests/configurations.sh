#!/usr/bin/env bash

source tests/common.sh || exit 1
: "${bundle:?}"
export WORKBENCH="$bundle" PATH="$bundle/bin:$PATH"
require_tools cmp direnv git grep ln mkdir mktemp realpath rm script stow taplo tmux touch zsh

tmp=$(mktemp --directory) || fail 'Cannot create a test directory.'
trap 'rm --recursive --force -- "$tmp"' EXIT
export HOME="$tmp/home"
repo="$tmp/repo"
state="$HOME/.local/state/workbench"
config="$HOME/.config"
source lifecycle/dotfiles.sh || exit 1
source lifecycle/preflight.sh || exit 1

prepare_configuration() {
    local extras="$repo/overrides/.config"

    mkdir --parents "$state" "$extras"/{git,zsh,shell,alacritty,tmux} || fail 'Setup failed.'
    ln --symbolic "$bundle" "$state/profile" || fail 'Cannot set the active profile.'
    printf '[user]\n    name = Example\n' >"$extras/git/user.config" || exit 1
    echo 'export FROM_SHELL=ready EDITOR=nano VISUAL=nano' >"$extras/shell/personal.sh" || exit 1
    echo "export FROM_ZSH=\$FROM_SHELL" >"$extras/zsh/personal.zsh" || exit 1
    echo 'set -g @example ready' >"$extras/tmux/personal.conf" || exit 1
    touch "$extras/alacritty/personal.toml" || exit 1

    mapfile -t directories <<<"${required:?}"
    mapfile -t sources <<<"${groups:?}"
    read_configs "${sources[@]}"
    check_configs
    link_configs
}

test_agent_instructions() {
    local standards="$bundle/share/engineering-standards" guide
    local codex="$HOME/.codex/AGENTS.md" copilot="$HOME/.copilot/copilot-instructions.md"

    guide=$(realpath --canonicalize-existing "$standards/guide.md") || fail 'Missing shared guide.'
    [[ $(<"$codex") == *"($guide)"* ]] || fail 'Missing absolute link to the shared guide.'
    cmp tests/fixtures/personal.md "$HOME/.claude/CLAUDE.md" || fail 'Cannot replace defaults.'

    local content personal team
    content=$(<"$copilot") || fail 'Missing Copilot instructions.'
    personal=$(<tests/fixtures/personal.md) || exit 1
    team=$(<tests/fixtures/team.md) || exit 1
    [[ $content == *"$(<"$codex")"*"$personal"*"$team"* ]] || fail 'Wrong instruction order.'
}

test_entry_files() {
    [[ $(git config --global --includes user.name) == Example ]] || fail 'Missing Git include.'
    [[ ! -e $config/zsh/prompt.zsh ]] || fail 'Disabled prompt is still present.'
    zsh -ic '[[ $FROM_ZSH == ready ]]' || fail 'Zsh did not load shell and Zsh settings.'

    # fzf only installs its widgets on an interactive terminal.
    local completion
    # Zsh expands the widget and completion names inside the terminal.
    # shellcheck disable=SC2016
    completion='[[ $(bindkey "^I") == *fzf-tab-complete &&
        $(bindkey "^R") == *fzf-history-widget &&
        -n ${_comps[git]} && -n ${_comps[age]} ]]'
    TERM=xterm script --quiet --return --command "zsh -ic '$completion'" /dev/null </dev/null \
        || fail 'Zsh completion is unavailable.'

    local imports
    imports=$(taplo get general.import <"$config/alacritty/alacritty.toml") \
        || fail 'Invalid Alacritty imports.'
    grep --fixed-strings --line-regexp --quiet "$config/alacritty/personal.toml" \
        <<<"${imports//\~/$HOME}" \
        || fail 'Missing Alacritty import.'
}

test_path_order() {
    local local_bin="$HOME/.local/bin" workbench_bin="$state/profile/bin" path order
    # A login shell, a login shell after environment.d and a development shell.
    for path in "$local_bin" "$local_bin:$workbench_bin:$local_bin" \
        "/dev:$workbench_bin:$local_bin"; do
        # Nested shells load the file again.
        # shellcheck disable=SC2016
        order=$(PATH="$path:$PATH" sh -c '. "$1" && . "$1" && echo "$PATH"' sh \
            "$config/shell/defaults.sh") || fail 'Cannot load the shell defaults.'
        [[ ${order%%"$local_bin:"*} == *"$workbench_bin:"* ]] \
            || fail "Local programs hide Workbench: $order"
        [[ $path != /dev:* || ${order%%"$workbench_bin:"*} == */dev:* ]] \
            || fail "Workbench hides the development shell: $order"
    done
}

test_zsh_history() {
    local output
    # Recall the older matching command, skipping the unrelated entry.
    output=$(printf 'echo match-one\necho unrelated\necho match-two\necho ma\033[A\033[A\nexit\n' \
        | TERM=xterm script --quiet --return --command 'zsh -i' /dev/null) \
        || fail 'Cannot run interactive Zsh.'
    [[ $(grep -c $'^match-one\r$' <<<"$output") == 2 ]] || fail 'Zsh prefix search failed.'
}

test_tmux() (
    export TMUX_TMPDIR="$tmp"
    unset TMUX
    tmux new-session -d -s test 'sleep infinity' || fail 'Cannot start tmux.'
    trap 'tmux kill-server' EXIT
    [[ $(tmux show-options -gv @example) == ready ]] || fail 'Missing tmux setting.'
)

test_direnv_trust() {
    local trusted="$HOME/client projects/team" other="$HOME/client projects-old" path
    mkdir "$other" || exit 1
    for path in "$trusted" "$other"; do
        echo 'export TRUST_TEST=yes' >"$path/.envrc" || exit 1
    done

    direnv exec "$trusted" bash -c "[[ \$TRUST_TEST == yes ]]" || fail 'Trusted project blocked.'
    if direnv exec "$other" true; then
        fail 'Trusted a sibling with a similar name.'
    fi

    configs=()
    remove_stale_links
    if direnv exec "$trusted" true; then
        fail 'Trust persisted after uninstall.'
    fi
}

prepare_configuration
test_agent_instructions
test_entry_files
test_path_order
test_zsh_history
test_tmux || exit 1
test_direnv_trust
