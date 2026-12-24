#!/usr/bin/env bash

source tests/common.sh || exit 1
source lifecycle/system/check-file.sh || exit 1

tmp=$(mktemp --directory) || fail 'Cannot create the system file fixture.'
trap 'rm --recursive --force -- "$tmp"' EXIT
target=$tmp/example.path
source=$tmp/first
mode=0644
activation=enable
root=$tmp/root

# Run the real file operations in the sandbox and simulate only the privileged boundary.
sudo() {
    case $1 in
        systemctl) echo "$2 $3" >>"$tmp/actions" ;;
        systemd-tmpfiles) [[ -z $TMPFILES_DOWN ]] && echo "create $3" >>"$tmp/actions" ;;
        /usr/bin/install)
            shift
            command install "$@"
            ;;
        mv) [[ -z $INTERRUPT ]] && command "$@" ;;
        *) command "$@" ;;
    esac
}

mkdir "$tmp/bin" || exit 1
ln --symbolic "$(type -P false)" "$tmp/bin/systemctl" || exit 1
export PATH="$tmp/bin:$PATH"

on_remove() {
    [[ -z $BUSY ]]
}

source lifecycle/system/files.sh || exit 1
echo initial >"$source" || exit 1
echo unrelated >"$target" || exit 1
expect_failure 'unmanaged' check_system_file "$target" "$root"
rm "$target" || exit 1
expect_failure 'Another program manages' check_system_file "$target" "$root" "$source"
check_system_file "$target" "$root" "$tmp/created" || fail 'Rejected a free path.'

install || exit 1
[[ $root -ef $source && $(<"$target") == initial ]] || fail 'Missing file or GC root.'
check_system_file "$target" "$root" "$source" || fail 'Rejected a path that this file created.'
grep --quiet 'enable example.path' "$tmp/actions" || fail 'Did not enable the path unit.'

source=$tmp/next
echo updated >"$source" || exit 1
INTERRUPT=1 expect_failure 'Cannot pin' install
install || exit 1
[[ $root -ef $source && $(<"$target") == updated ]] || fail 'Retry lost an update.'

echo edited >"$target" || exit 1
expect_failure 'modified' check_clean
expect_failure 'modified' clean
[[ $(<"$target") == edited ]] || fail 'Removed a modified file.'
cp "$source" "$target" || exit 1
BUSY=1 expect_failure 'Cannot clean up' clean
[[ -L $root ]] || fail 'Failed cleanup lost the GC root.'
clean || exit 1
clean || exit 1
[[ ! -e $target && ! -L $root ]] || fail 'Left the file or its GC root behind.'
grep --quiet 'disable example.path' "$tmp/actions" || fail 'Did not disable the path unit.'

target=$tmp/tmpfiles.d/example.conf
activation=
TMPFILES_DOWN=1 expect_failure 'Cannot apply' install
install || exit 1
grep --quiet --line-regexp "create $target" "$tmp/actions" \
    || fail 'Did not apply the tmpfiles rule.'
