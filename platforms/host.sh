# shellcheck shell=bash
# shellcheck disable=SC1091
source /etc/os-release || fail 'Cannot read /etc/os-release.'

require_tools dirname uname
platforms=$(dirname -- "${BASH_SOURCE[0]}") || fail 'Cannot locate the platform scripts.'
architecture=$(uname --machine) || fail 'Cannot determine the host architecture.'

case "$ID:$VERSION_ID:$architecture" in
    ubuntu:26.04:x86_64)
        ubuntu="$platforms/ubuntu"
        release="$ubuntu/$VERSION_ID"
        # shellcheck source=platforms/ubuntu/apt.sh
        source "$ubuntu/apt.sh" || fail 'Cannot load APT support.'
        # shellcheck source=platforms/ubuntu/26.04/install.sh
        source "$release/install.sh" || fail "Cannot load Ubuntu $VERSION_ID settings."
        ;;
    *) fail "Unsupported platform: $PRETTY_NAME on $architecture." ;;
esac
