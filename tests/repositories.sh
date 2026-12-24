#!/usr/bin/env bash
set -eo pipefail
source tests/common.sh
: "${generation:?}" "${backup:?}" "${restore:?}"
require_tools chmod cp find git git-lfs mkdir mktemp mv rm sed sha256sum sort stat tee touch

root=$(mktemp --directory)
trap 'rm --recursive --force -- "$root"' EXIT
export PASSWORD=secret WORKBENCH="$root/profile"
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME

run_test() {
    echo "Running $1"
    tmp="$root/$1"
    upstream="$tmp/upstream/old.git"
    export GIT_CONFIG_GLOBAL="$tmp/gitconfig"
    mkdir "$tmp"

    git config --global user.name Example
    git config --global user.email user@example.com
    git config --global init.defaultBranch main
    git config --global branch.autoSetupMerge simple
    git config --global core.trustCtime false
    git config --global "url.file://$tmp/upstream/.insteadOf" https://example.com/team/
    git lfs install --skip-repo >/dev/null
    git init --quiet "$upstream"
    commit "$upstream" first
    ("$1")
}

use_computer() {
    export HOME="$tmp/$1"
    export state="$HOME/.local/state/workbench"
    repositories="$HOME/client projects/repos"
    old="$repositories/old.git"
    mkdir --parents "$state" "$repositories"
}

apply() {
    "$generation/share/workbench/hooks" install 9<"$state"
}

# Usage: commit WORKTREE MESSAGE
commit() {
    git -C "$1" commit --quiet --allow-empty --message="$2"
}

# Usage: add_worktree DIRECTORY OPTION...
add_worktree() {
    git --git-dir="$old" worktree add --quiet "${@:2}" "$1" origin/main
}

test_apply() {
    local worktree first
    use_computer laptop
    worktree="$HOME/task"

    # A plain bare clone has no origin/ branches. Work in its worktrees must survive.
    git clone --quiet --bare "$upstream" "$old"
    git --git-dir="$old" worktree add --quiet -b task "$worktree"
    touch "$worktree/draft"
    first=$(git --git-dir="$old" rev-parse main)
    commit "$upstream" second

    expect_failure 'repositories: client projects/repos/new.git' apply
    [[ $(git -C "$worktree" rev-parse origin/HEAD) == "$(git -C "$upstream" rev-parse HEAD)" ]] \
        || fail 'Missing the origin/ branches.'
    [[ $(git -C "$worktree" rev-parse main) == "$first" ]] || fail 'Changed a local branch.'
    [[ $(git -C "$worktree" config get remote.origin.url) == https://example.com/team/old.git ]] \
        || fail 'Kept the previous URL.'
    [[ $(git -C "$worktree" status --porcelain) == '?? draft' ]] || fail 'Changed a worktree.'

    git clone --quiet "$upstream" "$tmp/upstream/new.git"
    apply
    git --git-dir="$repositories/new.git" rev-parse --quiet --verify origin/main >/dev/null \
        || fail 'Did not retry the failed clone.'

    rm --recursive --force -- "$repositories/new.git"
    git clone --quiet "$upstream" "$repositories/new.git"
    expect_failure 'not a bare repository' apply
}

test_fetch() {
    local unit fetch commit worktree
    use_computer laptop
    git clone --quiet "$upstream" "$tmp/upstream/new.git"
    apply
    worktree="$HOME/task"
    add_worktree "$worktree" -b task
    commit=$(git -C "$worktree" rev-parse HEAD)
    unit="$generation/share/workbench/dotfiles/.config/systemd/user/workbench-fetch.service"
    fetch=$(sed --quiet 's/^ExecStart=//p' "$unit")

    # One failure does not stop the other repositories.
    commit "$upstream" second
    mv "$tmp/upstream/new.git" "$tmp/upstream/offline.git"
    expect_failure 'Cannot fetch client projects/repos/new.git.' "$fetch"
    [[ $(git -C "$worktree" rev-parse origin/main) == "$(git -C "$upstream" rev-parse HEAD)" ]] \
        || fail 'Did not update the origin/ branches.'
    [[ $(git -C "$worktree" rev-parse HEAD) == "$commit" ]] || fail 'Changed a local branch.'

    mv "$tmp/upstream/offline.git" "$tmp/upstream/new.git"
    "$fetch"
}

# Fill a repository with every kind of work that only exists on this computer.
create_work() {
    add_worktree "$HOME/side" -b side
    commit "$HOME/side" 'Without a worktree'
    git --git-dir="$old" worktree remove "$HOME/side"

    add_worktree "$HOME/tasks/2/old" --detach
    commit "$HOME/tasks/2/old" 'Without a branch'

    add_worktree "$HOME/deleted" -b deleted
    rm --recursive "$HOME/deleted"

    add_worktree "$HOME/tasks/1/my old" -b task
    cd "$HOME/tasks/1/my old"
    git push --quiet --set-upstream origin task
    echo '*.o' >.gitignore
    echo '*.bin filter=lfs diff=lfs merge=lfs -text' >.gitattributes
    echo committed >committed.bin
    echo one | tee changed removed >/dev/null
    git add --all
    commit . Unpushed
    echo stashed >changed
    git stash --quiet

    # Git only finds this change of the same size because the index is as old as the file.
    touch --date=@1000000000 changed
    git update-index --refresh
    echo two >changed
    touch --date=@1000000000 changed "$(git rev-parse --git-path index)"
    echo new | tee 'new file' new.bin ignored.o >/dev/null
    rm removed
}

describe_work() {
    local worktree
    for worktree in "$HOME/tasks/1/my old" "$HOME/tasks/2/old"; do
        cd "$worktree"
        git --no-optional-locks status --short --branch
        git log --format=%s
        find . -type f ! -name .git ! -name ignored.o -exec sha256sum {} + | sort --key=2
    done
    git log --format=%s side
    git stash list --format=%s
}

test_backup() {
    local expected actual output task files
    git clone --quiet "$upstream" "$tmp/upstream/new.git"
    use_computer laptop
    apply
    create_work
    expected=$(describe_work)
    files=$(find "$HOME" -type f ! -path '*/lfs/*' -exec sha256sum {} + | sort)
    # The daily backup also has to work outside the directories that set a Git identity.
    printf '[include]\n    path = gitconfig\n[user]\n    name =\n    email =\n' >"$tmp/anonymous"
    output=$(GIT_CONFIG_GLOBAL="$tmp/anonymous" "$backup")
    [[ $output == *'repository-old: saved'* && $output == *'repository-new: nothing'* ]] \
        || fail "Expected only the repository with local work: $output"
    [[ $(find "$HOME" -type f ! -path '*/lfs/*' ! -path "$HOME/.local/share/workbench/backups/*" \
        -exec sha256sum {} + | sort) == "$files" ]] || fail 'The backup changed a repository.'

    cp --recursive "$HOME/.local/share/workbench/backups" "$tmp/copy"
    use_computer desktop
    expect_failure 'nix run .#apply first' "$restore" "$tmp/copy" all <<<y
    apply
    printf '#!%s\nexit 1\n' "$BASH" >"$old/hooks/post-checkout"
    chmod +x "$old/hooks/post-checkout"
    "$restore" "$tmp/copy" all <<<y
    actual=$(describe_work)
    [[ $actual == "$expected" ]] || fail "Expected: $expected. Got: $actual"
    [[ $(stat --format=%a "$HOME/tasks/1/my old/new file") == 644 ]] \
        || fail 'Restored private files.'
    [[ ! -e $HOME/deleted ]] || fail 'Restored a deleted worktree.'
    [[ -z $(git --git-dir="$old" for-each-ref refs/restored) ]] || fail 'Left temporary branches.'

    # Newer work wins. The saved files belong to the commit that they were changed on.
    task="$HOME/tasks/1/my old"
    git -C "$task" add --all
    commit "$task" Newer
    expected=$(describe_work)
    "$restore" "$tmp/copy" all <<<y
    [[ $(describe_work) == "$expected" ]] || fail 'Changed existing work.'
    rm --recursive "$task"
    "$restore" "$tmp/copy" all <<<y
    [[ $(git -C "$task" log -1 --format=%s) == Unpushed && $(<"$task/changed") == two ]] \
        || fail 'Mixed the saved files with a newer commit.'
    [[ $(git --git-dir="$old" log -1 --format=%s task) == Newer ]] || fail 'Changed a branch.'
}

run_test test_apply
run_test test_fetch
run_test test_backup
