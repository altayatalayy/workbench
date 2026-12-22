#!/usr/bin/env bash

source tests/common.sh || exit 1
source packages/passwordless-sudo/policy.sh || exit 1
directory=$(mktemp -d) || exit 1
trap 'rm -rf -- "$directory"' EXIT
target="$directory/99-workbench"

# Exercise real file operations in a temporary directory without privileges.
stat() {
    command stat -c '0:0:%a' "$3"
}

check_policy() {
    if [[ $# == 1 ]]; then
        [[ $1 == "$directory"/.workbench.*/rule && -f $1 && -z $invalid ]]
    else
        [[ -z $reject || ($reject == add && ! -e $target) ||
            ($reject == remove && -e $target) ]]
    fi
}

policy() {
    manage_policy "$directory" alice "$1"
}

expect_failure 'Unsupported' manage_policy "$directory" 'alice,bob' install
invalid=1 expect_failure 'Invalid Workbench' policy install
reject=add expect_failure 'Rejected' policy install
[[ ! -e $target ]] || fail 'Failed validation left a policy installed.'

policy install || exit 1
policy install || exit 1
[[ $(command stat -c %a "$target") == 440 ]] || fail 'Unexpected policy mode.'
grep -Fxq 'alice ALL=(ALL:ALL) NOPASSWD: ALL' "$target" || fail 'Incorrect sudo rule.'
reject=remove expect_failure 'Restored' policy remove
[[ -f $target ]] || fail 'Failed removal did not restore the policy.'
expect_failure 'Review' manage_policy "$directory" bob remove
policy remove || exit 1
policy remove || exit 1
[[ ! -e $target ]] || fail 'The policy remains after removal.'

echo edited >"$target" || exit 1
chmod 0440 "$target" || exit 1
expect_failure 'Review' policy install
expect_failure 'Review' policy remove
[[ $(<"$target") == edited ]] || fail 'Modified a foreign policy.'
mv "$target" "$directory/other" || exit 1
ln -s "$directory/other" "$target" || exit 1
expect_failure 'Unexpected' policy install
expect_failure 'Unexpected' policy remove
[[ -L $target ]] || fail 'Removed a symlink.'

# Nix supplies the generated hook. Never invoke a real sudo from this test.
if [[ -n ${generation:-} ]]; then
    echo "#!$BASH" >"$directory/sudo" || exit 1
    cat >>"$directory/sudo" <<'STUB'
[[ $1 == -- && -x $2 && $2 == */bin/workbench-sudo-policy ]] || exit 1
echo "$3" >>"$log"
STUB
    chmod +x "$directory/sudo" || exit 1
    export log="$directory/actions" profile="$generation" state="$directory"
    for action in install install clean; do
        PATH="$directory:$PATH" "$profile/share/workbench/hooks" "$action" || exit 1
    done
    [[ $(<"$log") == $'install\ninstall\nremove' ]] || fail 'Unexpected sudo lifecycle.'
fi
