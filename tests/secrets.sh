#!/usr/bin/env bash

source tests/common.sh || exit 1
: "${bundle:?}" "${fallback:?}" "${provision:?}" "${clientId:?}" "${setupId:?}"
require_tools cat chmod ln mkdir mv rm script sort touch

export HOME="$TMPDIR/home" BWS_ACCESS_TOKEN=ambient-token
unset GH_TOKEN GITHUB_TOKEN GH_ENTERPRISE_TOKEN GITHUB_ENTERPRISE_TOKEN PROBE_TOKEN
hooks="$bundle/share/workbench/lifecycle"
keyring="$HOME/keyring"
mkdir --parents "$keyring" "$HOME/client projects/home/deep" "$HOME/client projects-old" \
    "$HOME/elsewhere" || exit 1
ln --symbolic "$HOME/client projects" "$HOME/link" || exit 1

# Providers must never see a credential read for another variable.
isolated() {
    [[ -z $LOCAL_TOKEN$MIRROR_TOKEN$CLIENT_TOKEN$PROBE_TOKEN$GH_TOKEN ]]
}

# The tools call these by name, so exported functions replace the real commands.
secret-tool() {
    isolated || return 1
    case $1 in
        lookup)
            [[ $2 == service && $3 == workbench-keyring && $4 == name ]] || return 1
            echo "$5" >>"$HOME/lookups"
            if [[ -n $LOCKED ]]; then
                echo 'Keyring unavailable' >&2
                return 1
            fi
            [[ -f $keyring/$5 ]] && cat "$keyring/$5"
            ;;
        store)
            [[ $2 == --label=* && "$3 $4 $5" == 'service workbench-keyring name' ]] || return 1
            cat >"$keyring/$6"
            ;;
        *) return 1 ;;
    esac
}

bws() {
    local value
    isolated && [[ -z $INVALID && $1 == secret && $2 == get && $4 == --output ]] || return 1
    case "$BWS_ACCESS_TOKEN/$BWS_SERVER_URL/$3" in
        "company-token/https://vault.example/$setupId") value=setup-key ;;
        "partial/https://vault.example/$clientId" | "company-token/https://vault.example/$clientId")
            value=client-value
            ;;
        "mirror-token//$clientId") value=mirror-value ;;
        *)
            echo 'bws: unauthorized' >&2
            return 1
            ;;
    esac
    [[ $5 == none ]] || printf '{"value":"%s"}\n' "$value"
}

timeout() {
    [[ $1 == 30 && -z $SLOW ]] || return 124
    shift
    "$@"
}

export -f isolated secret-tool bws timeout
export keyring clientId setupId

store() {
    printf '%s' "$2" >"$keyring/$1" || exit 1
}

interactive() {
    SHELL="$BASH" script --quiet --return --command "$(printf '%q ' "$@")" /dev/null
}

expect_output() {
    local expected=$1 output
    shift
    output=$("$@") || fail "$* failed."
    [[ $output == *"$expected"* ]] || fail "Expected '$expected' from $*. Got: $output"
}

test_provisioning() {
    store bws-work company-token
    store bws-mirror mirror-token
    store github-personal private-value

    "$hooks/secrets" install </dev/null || fail 'Prompted for existing secrets.'
    [[ $(sort --unique "$HOME/lookups") == $'bws-mirror\nbws-work\ngithub-personal' ]] \
        || fail 'Provisioning read the wrong entries.'
    LOCKED=1 expect_failure 'Unlock the keyring' "$hooks/secrets" update </dev/null
    expect_failure 'Unknown secret bws/work' "$provision" provision "bws/work/$clientId"
    expect_failure 'Usage' "$provision" rotate keyring/bws-work

    rm "$keyring/bws-work" || exit 1
    expect_failure 'interactive terminal' "$hooks/secrets" install </dev/null
    interactive "$hooks/secrets" install <<<company-token >/dev/null \
        || fail 'Cannot provision only the missing secret.'
    [[ $(<"$keyring/bws-work") == company-token ]] || fail 'Did not store the BWS token.'

    # The candidate must read every configured secret before it replaces the stored token.
    expect_failure 'Kept the previous value' interactive "$provision" provision keyring/bws-work \
        <<<partial
    SLOW=1 expect_failure 'within 30 seconds' interactive "$provision" provision keyring/bws-work \
        <<<company-token
    [[ $(<"$keyring/bws-work") == company-token ]] || fail 'Replaced the token after a failure.'

    interactive "$provision" provision keyring/github-personal <<<rotated >/dev/null \
        || fail 'Cannot replace a keyring secret.'
    [[ $(<"$keyring/github-personal") == rotated ]] || fail 'Did not store the replacement.'
    store github-personal private-value
}

test_hooks() {
    local before

    cat >"$HOME/sudo" <<STUB || exit 1
#!$BASH
[[ -z \$NETBIRD_SETUP_KEY && ! -e "$HOME/enrolled-once" ]] || exit 1
touch "$HOME/enrolled-once" || exit 1
[[ \$* == 'netbird up --setup-key-file /dev/stdin' && \$(cat) == setup-key ]]
STUB
    chmod +x "$HOME/sudo" || exit 1
    ln --symbolic "$HOME/sudo" "$HOME/netbird" || exit 1

    WORKBENCH_RECORDS="$HOME" PATH="$HOME:$PATH" "$hooks/netbird" install \
        || fail 'NetBird enrollment failed.'
    LOCKED=1 INVALID=1 WORKBENCH_RECORDS="$HOME" "$hooks/netbird" install \
        || fail 'Repeated NetBird enrollment.'
    LOCKED=1 "$hooks/netbird" update || fail 'NetBird should only enroll on install.'

    "$hooks/client" install || fail 'The custom hook did not receive its secrets.'
    INVALID=1 expect_failure 'Cannot read secret bws/work' "$hooks/client" update
    before=$(<"$HOME/lookups")
    LOCKED=1 "$hooks/client" clean || fail 'Cleanup changed its environment or needed secrets.'
    [[ $(<"$HOME/lookups") == "$before" ]] || fail 'Cleanup read secrets.'
}

test_selection() {
    local probe="$bundle/bin/probe" output status

    cd "$HOME/elsewhere" || exit 1
    expect_output 'token=private-value mode=default' "$probe" </dev/null
    PROBE_TOKEN='' expect_output 'token=private-value mode=default' "$probe" </dev/null
    PROBE_TOKEN=explicit expect_output 'token=explicit mode= ' "$probe" </dev/null
    WORKBENCH_PROBE_PROFILE=work PROBE_TOKEN=explicit \
        expect_output 'token=client-value mode=work' "$probe" </dev/null
    WORKBENCH_PROBE_PROFILE=bogus expect_failure \
        'Unknown profile bogus in WORKBENCH_PROBE_PROFILE. Use: deep, default, work.' "$probe"

    : >"$HOME/lookups"
    LOCKED=1 expect_output 'token= mode= args=auth login' "$probe" auth login </dev/null
    LOCKED=1 expect_output 'args=--help' "$probe" --help </dev/null
    [[ ! -s $HOME/lookups ]] || fail 'Passthrough read secrets.'
    expect_output 'token=private-value mode=default args=auth credential stdin=request' \
        "$probe" auth credential <<<request

    output=$(PROBE_STATUS=7 "$probe" run <<<data)
    status=$?
    [[ $status == 7 && $output == *'args=run stdin=data'* ]] || fail 'Changed stdin or exit status.'

    cd "$HOME/client projects" || exit 1
    expect_output 'token=client-value mode=work' "$probe" </dev/null
    cd home || exit 1
    expect_output 'token=client-value mode=work' "$probe" </dev/null
    cd deep || exit 1
    expect_output 'token= mode=deep' "$probe" </dev/null
    cd "$HOME/client projects-old" || exit 1
    expect_output 'token=private-value mode=default' "$probe" </dev/null
    cd "$HOME/link" || exit 1
    expect_output 'token=client-value mode=work' "$probe" </dev/null

    LOCKED=1 expect_failure 'Unlock the keyring' "$probe" </dev/null
    mv "$keyring/bws-work" "$HOME/token" || exit 1
    expect_failure 'Secret keyring/bws-work is missing' "$probe" </dev/null
    mv "$HOME/token" "$keyring/bws-work" || exit 1
    cd "$HOME/elsewhere" || exit 1
    mv "$keyring/github-personal" "$HOME/token" || exit 1
    expect_failure 'Run: nix run .#secret -- provision keyring/github-personal' "$probe" </dev/null
    mv "$HOME/token" "$keyring/github-personal" || exit 1
}

credential() {
    "${1:-$bundle}/bin/gh" auth git-credential get <<<$'protocol=https\nhost=github.com\n'
}

test_packages() {
    local before

    cd "$HOME/client projects" || exit 1
    [[ $(credential) == *password=client-value* ]] || fail 'Wrong work token.'
    cd home || exit 1
    [[ $(credential) == *password=private-value* ]] || fail 'Wrong nested profile.'
    LOCKED=1 "$bundle/bin/gh" auth login --help >/dev/null || fail 'Native login read secrets.'
    [[ $(GH_TOKEN=explicit credential) == *password=explicit* ]] || fail 'Ignored GH_TOKEN.'
    [[ $(GITHUB_TOKEN=other credential) == *password=other* ]] || fail 'Ignored GITHUB_TOKEN.'
    [[ $(credential "$fallback") == *password=client-value* ]] || fail 'Ignored the default.'

    LOCKED=1 "$bundle/bin/bws" --version >/dev/null || fail 'BWS version read secrets.'
    WORKBENCH_BWS_PROFILE=bogus expect_failure 'WORKBENCH_BWS_PROFILE' "$bundle/bin/bws" secret list
}

test_provisioning
test_hooks
test_selection
test_packages
