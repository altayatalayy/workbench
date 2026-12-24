# shellcheck shell=bash
# Usage: restore_repository PATH
# Recreate what save_repository wrote to the current directory. Existing branches, stashes and
# worktrees win. What they replace stays under refs/restored/ in the repository.
restore_repository() {
    local refs ref name entry id commit path branch
    local -a entries=()
    repository="$HOME/$1"
    [[ -d $repository ]] || fail "Cannot find $repository. Run nix run .#apply first."
    # Backups are private, but other users such as build containers may read source files.
    umask 022

    if [[ -d lfs ]]; then
        cp --recursive --update=none -- lfs "$repository/"
    fi
    if [[ -f local.bundle ]]; then
        bare fetch --quiet "$PWD/local.bundle" '+refs/*:refs/restored/*'
    fi

    refs=$(bare for-each-ref --format='%(refname)' refs/restored/heads)
    for ref in $refs; do
        name=${ref#refs/restored/heads/}
        ensure_branch "$name" "$ref"
        if [[ $(bare rev-parse "refs/heads/$name") == "$(bare rev-parse "$ref")" ]]; then
            bare update-ref -d "$ref"
        else
            echo "Kept your branch $name. The saved one is $ref."
        fi
    done

    # Git does not recreate a worktree that was deleted by hand until it forgets the old one.
    bare worktree prune
    [[ ! -f worktrees ]] || mapfile -t entries <worktrees
    for entry in "${entries[@]}"; do
        IFS=$'\t' read -r id commit path branch <<<"$entry"
        if [[ -e $HOME/$path ]]; then
            echo "Kept $path. Its saved files are in refs/restored/files/$id."
        else
            restore_worktree "$HOME/$path" "$commit" "$branch" "refs/restored/files/$id"
        fi
    done

    ref=refs/restored/files/stash
    if ! bare show-ref --quiet --verify "$ref"; then
        return 0
    elif bare show-ref --quiet --verify refs/stash; then
        echo "Kept your stashes. The saved ones are in $ref."
    else
        bare --work-tree="$PWD" stash import "$ref"
        bare update-ref -d "$ref"
    fi
}

# Usage: restore_worktree DIRECTORY COMMIT BRANCH REF
restore_worktree() {
    local directory=$1 commit=$2 branch=$3 ref=$4
    [[ -z $branch ]] || ensure_branch "$branch" "$commit"

    # The files belong to this commit. A branch that moved on or is open elsewhere stays there.
    if [[ -z $branch || $(bare rev-parse "refs/heads/$branch") != "$commit" ]] \
        || ! bare worktree add --quiet "$directory" "$branch"; then
        bare worktree add --quiet --detach "$directory" "$commit"
        [[ -z $branch ]] || echo "Restored $directory without its branch $branch."
    fi
    # Switch the files to the saved ones, then unstage the difference. Filters such as Git LFS can
    # make new files look changed, so replace those too.
    git -C "$directory" read-tree --reset -u "$ref"
    git -C "$directory" reset --quiet
    bare update-ref -d "$ref"
}

# Usage: ensure_branch NAME COMMIT
ensure_branch() {
    if bare show-ref --quiet --verify "refs/heads/$1"; then
        return 0
    fi
    bare branch --quiet --no-track "$1" "$2"
    if bare show-ref --quiet --verify "refs/remotes/origin/$1"; then
        bare branch --quiet --set-upstream-to="origin/$1" "$1"
    fi
}

# Hooks can need tools that only the development shell of the project provides.
bare() {
    git -c core.hooksPath=/dev/null --git-dir="$repository" "$@"
}
