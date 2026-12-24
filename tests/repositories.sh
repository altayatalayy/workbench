#!/usr/bin/env bash

source tests/common.sh || exit 1
: "${generation:?}"
require_tools git mkdir mktemp rm touch

root=$(mktemp --directory) || fail 'Cannot create the test directory.'
trap 'rm --recursive --force -- "$root"' EXIT
export HOME="$root/home"
export state="$HOME/.local/state/workbench" WORKBENCH="$root/profile"
mkdir --parents "$state" || fail 'Cannot create the test home.'
exec 9<"$state" || fail 'Cannot open the test state.'

install_repositories() {
    "$generation/share/workbench/hooks" install || exit 1
}

test_apply() {
    local repos="$HOME/client projects/repos" upstream="$root/team" first second
    local old="$repos/old.git" worktree="$HOME/task"
    local -a commit=(git -C "$upstream/old.git" commit --quiet --allow-empty --message)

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

    expect_failure 'repositories: client projects/repos/new.git' install_repositories
    second=$(git -C "$upstream/old.git" rev-parse HEAD) || exit 1
    [[ $(git -C "$worktree" rev-parse origin/HEAD) == "$second" ]] \
        || fail 'Missing the origin/ branches.'
    [[ $(git -C "$worktree" rev-parse main) == "$first" ]] || fail 'Changed a local branch.'
    [[ $(git -C "$worktree" config get remote.origin.url) == https://example.com/team/old.git ]] \
        || fail 'Kept the previous URL.'
    [[ $(git -C "$worktree" status --porcelain) == '?? draft' ]] || fail 'Changed a worktree.'

    git clone --quiet "$upstream/old.git" "$upstream/new.git" || fail 'Cannot create new.git.'
    install_repositories
    git --git-dir="$repos/new.git" rev-parse --quiet --verify origin/main >/dev/null \
        || fail 'Did not retry the failed clone.'

    rm --recursive --force -- "$repos/new.git" || exit 1
    git clone --quiet "$upstream/new.git" "$repos/new.git" || fail 'Cannot clone new.git.'
    expect_failure 'not a bare repository' install_repositories
}

test_apply
