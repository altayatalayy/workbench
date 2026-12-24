# shellcheck shell=bash
: "${WORKBENCH:?}"
declare -A repositories

# Usage: set_up PATH URL
# Every step can run again, so this also completes interrupted and plain bare clones.
set_up() (
    # Credential helpers can choose the account by directory.
    cd "$HOME/${1%/*}" || exit 1
    export GIT_DIR="$PWD/${1##*/}"

    if [[ -e $GIT_DIR && $(git rev-parse --is-bare-repository) != true ]]; then
        fail "Move $GIT_DIR away, because it is not a bare repository."
    fi
    git init --quiet --bare || exit 1
    git config set remote.origin.url "$2" || exit 1

    # The first complete fetch creates origin/HEAD. Leave later ones to the user.
    ! git symbolic-ref --quiet refs/remotes/origin/HEAD >/dev/null || exit 0
    echo "Fetching $2"
    # git clone --bare leaves out this mapping to the origin/ branches.
    git config set remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*' || exit 1
    git fetch --quiet origin
)

install() {
    local path
    local -a failed=()

    # The current login session may not have the credential helpers on PATH yet.
    PATH="$WORKBENCH/bin:$PATH"
    for path in "${!repositories[@]}"; do
        set_up "$path" "${repositories[$path]}" || failed+=("$path")
    done
    ((${#failed[@]} == 0)) || fail "Cannot set up these repositories: ${failed[*]}"
}
