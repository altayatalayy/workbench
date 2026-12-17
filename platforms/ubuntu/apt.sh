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

prepare_bootstrap() {
    local packages=(ca-certificates)
    command -v curl >/dev/null || packages+=(curl)
    command -v xz >/dev/null || packages+=(xz-utils)

    install_missing "${packages[@]}"
    require_tools curl xz
}

check_repo() {
    local name=$1 signing_key=$2
    local key="/etc/apt/keyrings/$name.asc" repo="${release:?}/$name.sources"
    local source="/etc/apt/sources.list.d/$name.sources"

    if [[ -e /etc/apt/sources.list.d/$name.list ]]; then
        fail "Migrate /etc/apt/sources.list.d/$name.list to $name.sources before installing."
    fi
    if [[ -L $source ]] || { [[ -e $source ]] && ! cmp --silent "$repo" "$source"; }; then
        fail "Review $source before installing $name."
    fi
    if [[ -L $key ]] || { [[ -e $key ]] && ! cmp --silent "$signing_key" "$key"; }; then
        fail "Review the $name signing key at $key."
    fi
}

install_repo() {
    local name=$1 signing_key=$2
    local key="/etc/apt/keyrings/$name.asc" source="/etc/apt/sources.list.d/$name.sources"

    if [[ ! -e $key ]]; then
        sudo install -D --mode=0644 "$signing_key" "$key" || fail "Cannot install $key."
    fi
    if [[ ! -e $source ]]; then
        sudo install --mode=0644 "$release/$name.sources" "$source" \
            || fail "Cannot install $source."
    fi
}
