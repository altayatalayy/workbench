#!/usr/bin/env bash

source tests/common.sh || exit 1
: "${groups:?}" "${bundle:?}"
require_tools cat chmod cmp cp find grep ln mkdir mktemp mv readlink realpath rm stow touch unlink

root=$(mktemp --directory) || fail 'Cannot create the test directory.'
trap 'rm --recursive --force -- "$root"' EXIT

run_test() {
    local tmp="$root/$1"
    export HOME="$tmp/home"
    repo="$tmp/repo"
    state="$HOME/.local/state/workbench"
    config="$HOME/.config"
    packages="$tmp/packages"
    manifest="$tmp/manifest"

    mkdir --parents "$repo" "$state" "$config/git" || fail 'Cannot create the test checkout.'
    mkdir "$packages" "$manifest" || fail 'Cannot prepare the module directories.'
    touch "$manifest/directories" || fail 'Cannot prepare the project list.'

    local group
    for group in "$groups"/*; do
        cp --recursive --dereference "$group" "$packages/" || fail "Cannot copy $group."
    done
    chmod --recursive u+w "$packages" || fail 'Cannot make the test packages writable.'
    source lifecycle/directories.sh || exit 1
    source lifecycle/dotfiles.sh || exit 1

    read_modules
    echo "$repo" >"$state/checkout" || fail 'Cannot record the test checkout.'
    echo "Running $1"
    WORKBENCH="$bundle" PATH="$bundle/bin:$PATH" "$1" || fail "$1 failed."
}

read_modules() {
    printf '%s\n' "$packages"/* >"$manifest/dotfiles" || fail 'Cannot select modules.'
    read_configs "$manifest"
}

test_all_conflicts_are_reported() {
    local report conflict
    directories=(blocked/sub .zshenv/child)
    touch "$HOME/blocked" || fail 'Cannot create project conflicts.'
    echo original >"$config/git/config" || fail 'Cannot create the original Git config.'
    echo local >"$HOME/.zshenv" || fail 'Cannot create the original Zsh config.'
    mkdir "$config/nvim" || fail 'Cannot create the Neovim directory.'

    touch "$config/nvim/init.lua" || fail 'Cannot create a Neovim conflict.'

    if report=$(check_configs 2>&1); then
        fail 'Validation accepted existing configurations.'
    fi

    for conflict in .config/git/config .config/nvim/init.lua .zshenv blocked/sub .zshenv/child; do
        [[ $report == *"$conflict"* ]] || fail "Missing conflict for $conflict in $report"
    done
    [[ $(<"$config/git/config") == original ]] || fail 'Validation changed the Git config.'
    [[ ! -L $config/alacritty/alacritty.toml ]] || fail 'Validation linked Alacritty.'
    [[ -d $config/nvim && ! -L $config/nvim ]] || fail 'Validation replaced the Neovim directory.'
}

test_existing_directory_link_is_preserved() {
    mkdir "$tmp/old" || fail 'Cannot create the old Neovim directory.'
    ln --symbolic "$tmp/old" "$config/nvim" || fail 'Cannot link the old Neovim directory.'

    expect_failure '.config/nvim' check_configs

    [[ $(readlink "$config/nvim") == "$tmp/old" ]] || fail 'Replaced the existing link.'
    [[ ! -e $tmp/old/init.lua ]] || fail 'Wrote into the existing directory.'
}

test_install_and_checkout_ownership() {
    local nvim="$packages/neovim/.config/nvim"
    local git_config="$packages/git/.config/git/config"
    local original_repo=$repo

    check_configs
    link_configs

    [[ ! -L $config/nvim && $config/nvim/init.lua -ef $nvim/init.lua ]] \
        || fail 'Expected an individual link for init.lua.'
    [[ $config/git/config -ef $git_config ]] || fail 'Stow did not link the Git config.'
    repo="$tmp/other" expect_failure "$original_repo" check_checkout
}

test_retry_after_partial_restow() {
    check_configs
    link_configs
    cp "$state/links" "$tmp/original-links" || fail 'Cannot save the original list.'
    touch "$packages/alacritty/.new" || fail 'Cannot add an Alacritty dotfile.'
    check_configs

    # Git fails after Alacritty has linked its new file.
    echo local >"$HOME/.conflict" || fail 'Cannot create a local file.'
    touch "$packages/git/.conflict" || fail 'Cannot create the late conflict.'
    expect_failure '.conflict' link_configs

    cmp "$tmp/original-links" "$state/links" || fail 'Failed restow replaced the dotfile list.'
    [[ -L $HOME/.new ]] || fail 'Expected Alacritty to be partially linked.'

    # Removing the package prevents Stow from cleaning up the pending link itself.
    mv "$packages/alacritty" "$tmp/alacritty" || fail 'Cannot simulate package removal.'
    read_modules
    rm "$HOME/.conflict" || fail 'Cannot clear the late conflict.'
    check_configs
    [[ -L $HOME/.new ]] || fail 'Validation removed a stale link.'
    link_configs

    [[ ! -L $HOME/.new ]] || fail 'Retry left a link from the failed restow.'
    [[ ! -L $config/alacritty/alacritty.toml ]] || fail 'Retry left the old Alacritty link.'
    [[ ! -e $state/links.pending ]] || fail 'Retry left a pending manifest.'
}

test_uninstall_preserves_user_files() {
    echo private >"$config/git/personal.config" || fail 'Cannot create private Git settings.'
    check_configs
    link_configs
    mv "$packages/git" "$tmp/git" || fail 'Cannot remove the Git package.'
    ln --symbolic --force "$tmp/local" "$config/git/ignore" || fail 'Cannot replace a managed link.'

    configs=()
    remove_stale_links

    [[ $(<"$config/git/personal.config") == private ]] || fail 'Private Git settings changed.'
    [[ $(readlink "$config/git/ignore") == "$tmp/local" ]] || fail 'Removed a user-owned link.'
    [[ ! -L $config/nvim/init.lua ]] || fail 'Left Neovim linked.'
    [[ ! -L $config/git/config ]] || fail 'Left a link from the removed Git package.'
}

test_overrides() {
    local overrides="$repo/overrides" git="$config/git" lock="$config/nvim/nvim-pack-lock.json"
    check_configs
    link_configs
    echo local >"$lock" || fail 'Cannot write application state.'

    mkdir --parents "$overrides/.config/git" || fail 'Cannot create overrides.'
    echo custom >"$overrides/.config/git/config" || fail 'Cannot override Git.'
    echo extra >"$overrides/.extra" || fail 'Cannot add a dotfile.'
    read_modules
    check_configs
    link_configs
    [[ $git/config -ef $overrides/.config/git/config ]] || fail 'Missing override.'
    [[ $git/ignore -ef $packages/git/.config/git/ignore ]] || fail 'Lost a default.'
    [[ $HOME/.extra -ef $overrides/.extra ]] || fail 'Missing extra file.'

    mv "$packages/git" "$packages/git-next" || fail 'Cannot change generation.'
    echo newer >"$packages/git-next/.config/git/ignore" || fail 'Cannot change a default.'
    read_modules
    check_configs
    link_configs
    [[ $(<"$git/config") == custom && $(<"$git/ignore") == newer ]] \
        || fail 'Update did not preserve precedence.'

    unlink "$overrides/.config/git/config" || fail 'Cannot remove the override.'
    read_modules
    check_configs
    link_configs
    [[ $git/config -ef $packages/git-next/.config/git/config ]] || fail 'Default not restored.'

    mv "$overrides" "$tmp/removed" || fail 'Cannot remove overrides.'
    read_modules
    check_configs
    link_configs
    [[ ! -L $HOME/.extra ]] || fail 'Left an override linked.'
    [[ $(<"$lock") == local ]] || fail 'Changed application state.'
}

test_override_conflicts() {
    mkdir "$repo/overrides" || fail 'Cannot create overrides.'
    touch "$repo/overrides/.config" || fail 'Cannot mask a directory.'
    read_modules
    expect_failure 'beneath file .config' check_configs

    mv "$repo/overrides/.config" "$repo/overrides/.zshenv" || fail 'Cannot move the override.'
    echo private >"$HOME/.zshenv" || fail 'Cannot create an unmanaged file.'
    expect_failure '.zshenv' check_configs
    [[ $(<"$HOME/.zshenv") == private ]] || fail 'Changed an unmanaged file.'
}

test_duplicate_modules() {
    touch "$packages/git/.zshenv" || fail 'Cannot create a duplicate.'
    expect_failure 'Duplicate target .zshenv' check_configs
}

test_user_git_config() {
    local git_dir="$repo/overrides/.config/git" clients="$HOME/client projects" directory name
    ln --symbolic "$bundle" "$state/profile" || fail 'Cannot set the active profile.'
    mkdir --parents "$git_dir" || fail 'Cannot prepare user dotfiles.'
    for name in user company team; do
        printf '[user]\n    name = %s\n' "$name" >"$git_dir/$name.config" \
            || fail "Cannot set $name."
    done

    cat >>"$git_dir/user.config" <<'EOF' || exit 1
[includeIf "gitdir:~/client projects/"]
    path = company.config
[includeIf "gitdir:~/client projects/team/"]
    path = team.config
EOF

    read_configs "$bundle/share/workbench"
    check_configs
    link_configs
    check_configs
    link_configs

    for directory in "$clients" "$clients/team" "$HOME/sandbox"; do
        [[ -d $directory ]] || fail "Missing $directory."
        git -C "$directory" init --quiet || fail "Cannot initialize $directory."
    done
    [[ $(git -C "$HOME/sandbox" config user.name) == user ]] || fail 'Missing user fallback.'
    [[ $(git -C "$clients" config user.name) == company ]] || fail 'Missing project override.'
    [[ $(git -C "$clients/team" config user.name) == team ]] || fail 'Wrong nested override.'
    git -C "$clients" config user.name repo || fail 'Cannot set the repository override.'
    [[ $(git -C "$clients" config user.name) == repo ]] || fail 'Ignored repository override.'

    configs=()
    remove_stale_links
    [[ ! -L $config/git/user.config && -d $clients/.git ]] || fail 'Incorrect project cleanup.'
}

test_agent_instructions() {
    local standards="$bundle/share/engineering-standards"
    local codex="$HOME/.codex/AGENTS.md"
    local file files=(
        "$codex"
        "$HOME/.claude/CLAUDE.md"
        "$HOME/.copilot/copilot-instructions.md"
    )

    read_configs "$bundle/share/workbench"
    check_configs
    link_configs

    [[ -s $standards/AGENTS.md ]] || fail 'Missing engineering standards.'
    for file in "${files[@]}"; do
        [[ -L $file ]] || fail "Missing instructions at $file."
    done

    local source
    source=$(realpath "$standards") || fail 'Cannot resolve the standards directory.'
    [[ -s $source/general.md && -d $source/languages ]] || fail 'Missing engineering guides.'
    grep --fixed-strings --quiet "($source/general.md)" "$codex" \
        || fail 'Missing absolute link to the general guidelines.'
    grep --fixed-strings --quiet "($source/languages/)" "$codex" \
        || fail 'Missing absolute link to the language guides directory.'

    cmp tests/fixtures/personal.md "$HOME/.claude/CLAUDE.md" || fail 'Cannot replace standards.'
    {
        cat "$codex"
        echo
        cat tests/fixtures/personal.md
        echo
        cat tests/fixtures/team.md
    } | cmp - "$HOME/.copilot/copilot-instructions.md" || fail 'Wrong instruction order.'

    read_modules
    check_configs
    link_configs

    for file in "${files[@]}"; do
        [[ ! -L $file ]] || fail "Left instructions at $file after removing the agents."
    done
}

test_entry_files() {
    local extras="$repo/overrides/.config"
    mkdir --parents "$extras"/{zsh,shell,alacritty,tmux} || fail 'Cannot prepare extra files.'
    echo 'export FROM_SHELL=ready' >"$extras/shell/personal.sh" || exit 1
    echo "export FROM_ZSH=\$FROM_SHELL" >"$extras/zsh/personal.zsh" || exit 1
    echo 'set -g base-index 7' >"$extras/tmux/personal.conf" || exit 1
    touch "$extras/alacritty/personal.toml" || exit 1

    read_configs "$bundle/share/workbench"
    check_configs
    link_configs
    [[ ! -e $config/zsh/prompt.zsh ]] || fail 'Disabled prompt is still present.'
    [[ $(<"$config/alacritty/alacritty.toml") == *personal.toml* ]] || fail 'Missing import.'

    ln --symbolic "$bundle" "$state/profile" || fail 'Cannot set the active profile.'
    "$bundle/bin/zsh" -ic "[[ \$FROM_ZSH == ready && -n \$HISTFILE ]]" || fail "Zsh startup failed."

    (
        export TMUX_TMPDIR="$tmp"
        unset TMUX
        tmux new-session -d -s test 'sleep infinity' || fail 'Cannot start tmux.'
        trap 'tmux kill-server' EXIT
        [[ $(tmux show-options -gv prefix) == C-a ]] || fail 'Missing default tmux bindings.'
        [[ $(tmux show-options -gv base-index) == 7 ]] || fail 'Missing tmux override.'
    ) || fail 'tmux startup failed.'
}

test_direnv_trust() (
    read_configs "$bundle/share/workbench"
    check_configs
    link_configs
    local trusted="$HOME/client projects/team" other="$HOME/client projects-old"
    mkdir "$other" || exit 1
    for path in "$trusted" "$other"; do
        echo 'export TRUST_TEST=yes' >"$path/.envrc" || exit 1
    done

    direnv exec "$trusted" bash -c "[[ \$TRUST_TEST == yes ]]" || fail "Trusted project blocked."
    expect_failure 'is blocked' direnv exec "$other" true

    read_modules
    check_configs
    link_configs
    [[ ! -L $config/direnv/direnv.toml ]] || fail 'Kept an obsolete trust list.'
    expect_failure 'is blocked' direnv exec "$trusted" true
)

run_test test_direnv_trust
run_test test_agent_instructions
run_test test_entry_files
run_test test_user_git_config
run_test test_overrides
run_test test_override_conflicts
run_test test_duplicate_modules
run_test test_all_conflicts_are_reported
run_test test_existing_directory_link_is_preserved
run_test test_install_and_checkout_ownership
run_test test_retry_after_partial_restow
run_test test_uninstall_preserves_user_files
