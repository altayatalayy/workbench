# shellcheck shell=bash
: "${state:?}" "${profile:?}" "${repo:?}"
stow_dir="$state/stow"

# Usage: run_stow DIRECTORY DEFAULTS [OPTION...]
# Overrides from the checkout replace the merged defaults.
run_stow() {
    local directory=$1 defaults=$2
    local -a packages=(defaults)
    [[ ! -d $repo/overrides ]] || packages+=(overrides)

    mkdir --parents "$directory" || fail "Cannot create $directory."
    # The marker lets a simulation elsewhere recognize the installed links.
    touch "$directory/.stow" || fail "Cannot mark $directory."
    ln --symbolic --force --no-target-directory "$defaults" "$directory/defaults" \
        || fail "Cannot register $defaults."
    ln --symbolic --force --no-target-directory "$repo/overrides" "$directory/overrides" \
        || fail "Cannot register $repo/overrides."
    stow --dir="$directory" --target="$HOME" --no-folding --override='.*' "${@:3}" "${packages[@]}"
}

list_dotfiles() {
    local -a sources=("$1")
    [[ ! -d $repo/overrides ]] || sources+=("$repo/overrides")
    find -H "${sources[@]}" \( -type f -o -type l \) -printf '%P\0'
}

# Stow would replace a default file with a link to the whole directory.
check_overrides() {
    local defaults=$1 directory failed=0
    if [[ ! -d $repo/overrides ]]; then
        [[ ! -e $repo/overrides && ! -L $repo/overrides ]] \
            || fail "Expected a directory at $repo/overrides."
        return 0
    fi

    while IFS= read -r -d '' directory; do
        [[ -f $defaults/$directory ]] || continue
        echo "The directory overrides/$directory cannot replace a file." >&2
        failed=1
    done < <(find -H "$repo/overrides" -mindepth 1 -type d -printf '%P\0')
    return "$failed"
}

check_dotfiles() {
    local defaults=$1 report failed=0
    check_overrides "$defaults" || failed=1
    if ! report=$(run_stow "${tmp:?}/stow" "$defaults" --simulate 2>&1); then
        printf '%s\n' "$report" >&2
        failed=1
    fi
    return "$failed"
}

# Usage: unlink_dotfiles [--all]
# Remove the recorded links that lead nowhere, or all of them.
unlink_dotfiles() {
    local path target link
    [[ -f $state/links ]] || return 0
    while IFS= read -r -d '' path; do
        target="$HOME/$path"
        [[ -L $target ]] || continue
        [[ ${1:-} == --all || ! -f $target ]] || continue

        # Stow creates relative links. Leave links that the user put in their place.
        link=$(readlink "$target") || fail "Cannot read $target."
        link=$(realpath --canonicalize-missing --no-symlinks "${target%/*}/$link") \
            || fail "Cannot resolve $target."
        [[ $link == "$stow_dir"/* ]] || continue
        unlink "$target" || fail "Cannot remove $target."
    done <"$state/links" || fail 'Cannot read the dotfile list.'
}

link_dotfiles() {
    local defaults="$profile/share/workbench/dotfiles"
    unlink_dotfiles

    # A failed run leaves links from both lists, so keep the old list until Stow succeeds.
    list_dotfiles "$defaults" >"${tmp:?}/links" || fail 'Cannot list the dotfiles.'
    cat "$tmp/links" >>"$state/links" || fail 'Cannot record the dotfiles.'
    run_stow "$stow_dir" "$defaults" || fail 'Cannot link the dotfiles.'
    mv "$tmp/links" "$state/links" || fail 'Cannot save the dotfile list.'
}
