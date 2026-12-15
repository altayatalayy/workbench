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

    require_tools dpkg-query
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
