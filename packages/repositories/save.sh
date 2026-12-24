# shellcheck shell=bash
# Usage: save_repository PATH
# Write the work that only exists on this computer to the current directory. The repository and
# its worktrees stay as they are, so this can run while the user works in them.
save_repository() {
    local home repository paths path commit branch stash ids id object count=0
    local -a local_work=(--branches --glob=refs/files --not --remotes)
    home=$(realpath -- "$HOME")
    repository="$home/$1"
    [[ -d $repository ]] || return 0

    # Collect the work in a copy that borrows the objects of the repository.
    copy=$(mktemp --directory)
    trap 'rm --recursive --force -- "$copy"' EXIT
    git clone --quiet --mirror --shared -- "$repository" "$copy"
    export GIT_OBJECT_DIRECTORY="$copy/objects"
    export GIT_ALTERNATE_OBJECT_DIRECTORIES="$repository/objects"

    paths=$(git --git-dir="$repository" worktree list --porcelain | sed --quiet 's/^worktree //p')
    while IFS= read -r path; do
        # The list includes the bare repository itself and worktrees that were deleted by hand.
        [[ $path == "$home"/* && -e $path/.git ]] || continue
        count=$((count + 1))
        commit=$(git -C "$path" rev-parse HEAD)
        branch=$(git -C "$path" branch --show-current)
        save_files "$path" "$commit" "refs/files/$count"
        printf '%s\t%s\t%s\t%s\n' "$count" "$commit" "${path#"$home"/}" "$branch" >>worktrees
    done <<<"$paths"

    if git --git-dir="$repository" show-ref --quiet --verify refs/stash; then
        stash=$(git --git-dir="$repository" --work-tree="$copy" stash export --print)
        git --git-dir="$copy" update-ref refs/files/stash "$stash"
    fi

    # Git refuses to create an empty bundle.
    if [[ -n $(git --git-dir="$copy" rev-list --max-count=1 "${local_work[@]}") ]]; then
        git --git-dir="$copy" bundle create --quiet "$PWD/local.bundle" "${local_work[@]}"
    fi

    # Commits only contain pointers to LFS files. Pointers are smaller than 1 KB.
    ids=$(git --git-dir="$copy" rev-list --objects --no-object-names --filter=blob:limit=1k \
        "${local_work[@]}" | git --git-dir="$copy" cat-file --batch \
        | LC_ALL=C sed --quiet 's/^oid sha256:\([0-9a-f]\{64\}\)$/\1/p')
    for id in $ids; do
        object="lfs/objects/${id:0:2}/${id:2:2}/$id"
        [[ ! -f $repository/$object ]] || install -D "$repository/$object" "$object"
    done
}

# Usage: save_files WORKTREE COMMIT REF
# Commit all files of a worktree to the copy, using another index than the user. As with git add,
# Git LFS keeps changed files in the repository, where the caller finds them.
save_files() (
    cd -- "$1" || exit 1
    index=$(git rev-parse --path-format=absolute --git-path index)
    # Git compares the age of the index with the files to find changes made in the same second.
    cp --preserve=timestamps -- "$index" "$copy/index"
    export GIT_INDEX_FILE="$copy/index"
    git add --all
    tree=$(git write-tree)
    saved=$(git -c user.name=Workbench -c user.email=workbench@localhost \
        commit-tree -p "$2" -m 'Files of a worktree' "$tree")
    git --git-dir="$copy" update-ref "$3" "$saved"
)
