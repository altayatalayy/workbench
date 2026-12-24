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
        sudo apt-get update || fail 'Cannot refresh the Ubuntu package index.'
        sudo env DEBIAN_FRONTEND=noninteractive apt-get install \
            --yes --no-remove --no-install-recommends "${missing[@]}" \
            || fail "Cannot install Ubuntu packages: ${missing[*]}"
    fi
}

# Accept a missing file or one of the contents that Workbench installs.
check_apt_file() {
    local target=$1 source
    [[ -e $target || -L $target ]] || return 0
    for source in "${@:2}"; do
        if [[ ! -L $target ]] && cmp --silent "$source" "$target"; then
            return 0
        fi
    done
    fail "Review $target before installing."
}

install_apt_file() {
    local target=$1 source=$2
    cmp --silent "$source" "$target" && return 0
    sudo install -D --mode=0644 "$source" "$target" || fail "Cannot install $target."
}
