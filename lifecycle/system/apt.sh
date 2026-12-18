# shellcheck shell=bash
package_installed() {
    local status
    status=$(dpkg-query --show --showformat='${db:Status-Status}' "$1" 2>/dev/null)
    case $? in
        0) [[ $status == installed ]] ;;
        1) return 1 ;;
        *) fail "Cannot read the package status for $1." ;;
    esac
}

install_missing() {
    local package missing=()

    for package in "$@"; do
        package_installed "$package" || missing+=("$package")
    done

    if ((${#missing[@]})); then
        require_tools apt-get sudo
        sudo apt-get update || fail 'Cannot refresh the Ubuntu package index.'
        sudo env DEBIAN_FRONTEND=noninteractive apt-get install \
            --yes --no-remove --no-install-recommends "${missing[@]}" \
            || fail "Cannot install Ubuntu packages: ${missing[*]}"
    fi
}

check_conflicts() {
    local package conflicts=()
    for package in "$@"; do
        if package_installed "$package"; then
            conflicts+=("$package")
        fi
    done
    if ((${#conflicts[@]})); then
        fail "Review and remove conflicting packages: ${conflicts[*]}"
    fi
}

# Check all repository files before installing any of them.
declare -a pending_files=()
check_file() {
    local target=$1 source=$2 previous
    if [[ -L $target || (-e $target && ! -f $target) ]]; then
        fail "Review $target before installing."
    fi
    if [[ ! -e $target ]]; then
        pending_files+=("$source" "$target")
        return 0
    fi
    cmp --silent "$source" "$target" && return 0

    for previous in "${@:3}"; do
        if cmp --silent "$previous" "$target"; then
            pending_files+=("$source" "$target")
            return 0
        fi
    done
    fail "Review $target before installing."
}

check_repo() {
    local name=$1 key=$2
    local legacy="/etc/apt/sources.list.d/$name.list"

    [[ ! -e $legacy && ! -L $legacy ]] || fail "Migrate $legacy to $name.sources first."
    check_file "/etc/apt/keyrings/$name.asc" "$key"
    check_file "/etc/apt/sources.list.d/$name.sources" "${@:3}"
}

install_repositories() {
    local index source target

    # APT needs the system trust store before contacting HTTPS repositories.
    install_missing ca-certificates
    for ((index = 0; index < ${#pending_files[@]}; index += 2)); do
        source=${pending_files[index]}
        target=${pending_files[index + 1]}
        sudo install -D --mode=0644 "$source" "$target" \
            || fail "Cannot install $target."
    done
}
