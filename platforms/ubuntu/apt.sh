# shellcheck shell=bash
install_missing() {
    local package status
    local missing=()

    require_tools dpkg-query
    for package in "$@"; do
        status=$(dpkg-query --show --showformat='${db:Status-Status}' "$package" 2>/dev/null)
        case $? in
            0) [[ $status == installed ]] || missing+=("$package") ;;
            1) missing+=("$package") ;;
            *) fail "Cannot read the package status for $package." ;;
        esac
    done

    if ((${#missing[@]})); then
        require_tools apt-get sudo
        sudo apt-get update || fail 'Cannot refresh the Ubuntu package index.'
        sudo env DEBIAN_FRONTEND=noninteractive apt-get install \
            --yes --no-install-recommends "${missing[@]}" \
            || fail "Cannot install Ubuntu packages: ${missing[*]}"
    fi
}
