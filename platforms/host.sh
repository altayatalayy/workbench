# shellcheck shell=bash
# shellcheck disable=SC1091
source /etc/os-release || fail 'Cannot read /etc/os-release.'
platforms=$(dirname -- "${BASH_SOURCE[0]}") || fail 'Cannot locate the platform scripts.'

case "$ID:$VERSION_ID:$(uname --machine)" in
    ubuntu:26.04:x86_64)
        # shellcheck source=platforms/ubuntu/apt.sh
        source "$platforms/ubuntu/apt.sh" || fail 'Cannot load APT support.'
        # shellcheck source=platforms/ubuntu/26.04.sh
        source "$platforms/ubuntu/$VERSION_ID.sh" || fail 'Cannot load Ubuntu settings.'
        ;;
    *) fail "Unsupported platform: $PRETTY_NAME on $(uname --machine)." ;;
esac
