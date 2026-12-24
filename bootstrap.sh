#!/usr/bin/env bash

nix_config="${XDG_CONFIG_HOME:-$HOME/.config}/nix/nix.conf"
export PATH="/nix/var/nix/profiles/default/bin:$HOME/.nix-profile/bin:$PATH"

fail() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

require_tools() {
    local tool

    for tool in "$@"; do
        command -v "$tool" >/dev/null || fail "Install $tool and check PATH."
    done
}

install_nix() {
    local url=https://releases.nixos.org/nix/nix-2.31.2/install
    local digest=078e2ffeddf6a9c1f22adf41458ccc46a58bb26911a9e01579645314f9982994
    local installer="$workspace/install"

    require_tools curl sha256sum sudo
    sudo --validate || fail 'The Nix daemon installer requires sudo access.'

    if ! command -v xz >/dev/null; then
        require_tools apt-get
        sudo apt-get update || fail 'Cannot refresh the Ubuntu package index.'
        sudo apt-get install --yes --no-remove --no-install-recommends xz-utils \
            || fail 'Cannot install xz-utils.'
    fi

    curl --fail --silent --show-error --location --output "$installer" "$url" \
        || fail "Cannot download $url."
    sha256sum --check <<<"$digest  $installer" || fail 'Nix installer checksum mismatch.'
    bash "$installer" --daemon --yes || fail 'Nix daemon installation failed.'
    require_tools nix
}

flakes_enabled() {
    local features

    features=$(nix config show experimental-features) || return 1
    [[ " $features " == *" flakes "* ]]
}

add_nix_setting() {
    grep --quiet --no-messages --fixed-strings --line-regexp "$1" "$nix_config" && return
    mkdir --parents "${nix_config%/*}" || fail "Cannot create ${nix_config%/*}."
    printf '\n%s\n' "$1" >>"$nix_config" || fail "Cannot write $nix_config."
}

enable_flakes() {
    nix --extra-experimental-features nix-command config show experimental-features >/dev/null \
        || fail 'Cannot read the Nix configuration.'
    add_nix_setting 'extra-experimental-features = nix-command flakes'
    flakes_enabled || fail "Check that Nix reads $nix_config."
}

# Nix runs one build at a time by default. Every build can use all cores, so a quarter of them
# is nearly as fast as one build per core and needs less memory.
enable_parallel_builds() {
    local current cores builds
    current=$(nix config show max-jobs) || fail 'Cannot read the Nix configuration.'
    if [[ $current != 1 ]] \
        || grep --quiet --no-messages '^ *max-jobs *=' /etc/nix/nix.conf "$nix_config"; then
        return 0
    fi

    cores=$(nproc) || fail 'Cannot count the processor cores.'
    # Round up, so the result is never zero.
    builds=$(((cores + 3) / 4))
    ((builds == 1)) || add_nix_setting "max-jobs = $builds"
}

init_repository() (
    local template=$1 git_path

    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

    if ! command -v git >/dev/null; then
        git_path=$(nix build --no-link --print-out-paths nixpkgs#gitMinimal) \
            || fail 'Cannot obtain Git from Nix.'
        export PATH="$git_path/bin:$PATH"
        require_tools git
    fi

    mkdir -- "$workspace/repo" || fail 'Cannot create the temporary repository.'
    cd -- "$workspace/repo" || fail 'Cannot enter the temporary repository.'
    git init --quiet || fail 'Cannot initialize Git.'
    git symbolic-ref HEAD refs/heads/main || fail 'Cannot set the initial Git branch.'
    nix flake init --template "github:altayatalayy/workbench#$template" \
        || fail "Cannot initialize the $template template."
    sed --in-place "s/^  platform = .*/  platform = \"$ID-$VERSION_ID\";/" user.nix \
        || fail 'Cannot select the host platform.'
    git add --force --all || fail 'Cannot stage the template files.'
)

main() {
    local usage='Usage: bootstrap.sh {desktop|developer|full} DESTINATION'
    local destination parent

    [[ $# == 2 && -n $2 ]] || fail "$usage"
    case $1 in
        desktop | developer | full) ;;
        *) fail "$usage" ;;
    esac

    ((EUID != 0)) || fail 'Run bootstrap as a regular user.'
    [[ $HOME == /* && -w $HOME ]] || fail 'HOME must be a writable absolute directory.'
    require_tools dirname grep mkdir mktemp mv nproc rm sed uname

    # shellcheck disable=SC1091
    source /etc/os-release || fail 'Cannot read /etc/os-release.'
    [[ $ID:$VERSION_ID:$(uname --machine) == ubuntu:@(20|22|24|26).04:x86_64 ]] \
        || fail 'Workbench requires Ubuntu 20.04, 22.04, 24.04 or 26.04 on x86-64.'

    destination=${2%/}
    [[ -n $destination && ! -e $destination && ! -L $destination ]] \
        || fail "Choose a new destination. $2 already exists."
    parent=$(dirname -- "$destination") || fail 'Cannot determine the parent directory.'
    mkdir --parents -- "$parent" || fail "Cannot create $parent."

    workspace=$(mktemp --directory -- "$parent/.workbench.XXXXXXXX") \
        || fail "Cannot create a temporary directory in $parent."
    trap 'rm --recursive --force -- "$workspace"' EXIT

    if ! command -v nix >/dev/null; then
        install_nix
    fi
    if ! flakes_enabled 2>/dev/null; then
        enable_flakes
    fi
    enable_parallel_builds
    nix store ping || fail 'Check the Nix daemon and your access to the Nix store.'

    init_repository "$1" || exit 1
    # Some versions of mv succeed when --no-clobber skips an existing destination.
    if ! mv --no-target-directory --no-clobber -- "$workspace/repo" "$destination" \
        || [[ -e $workspace/repo ]]; then
        fail "Cannot move the repository to $destination."
    fi

    echo 'Open a new login shell if Nix was just installed.'
    printf 'cd -- %q\n' "$destination"
    echo 'Edit user.nix and overrides/.config/git/user.config, then run nix run .#apply.'
}

main "$@" </dev/null
