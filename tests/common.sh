# shellcheck shell=bash
source lifecycle/common.sh || exit 1

expect_failure() {
    local expected=$1 output
    shift

    if output=$("$@" 2>&1); then
        fail "Expected $* to fail with '$expected', but it succeeded."
    fi
    if [[ $output != *"$expected"* ]]; then
        fail "Expected '$expected' from $*. Got: $output"
    fi
}
