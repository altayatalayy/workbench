#!/usr/bin/env bash

source tests/common.sh || exit 1
: "${bundle:?}" "${fallback:?}" "${provision:?}" "${githubId:?}"

export HOME="$TMPDIR/home" BWS_ACCESS_TOKEN=ignored
unset GH_TOKEN GITHUB_TOKEN
hooks="$bundle/share/workbench/lifecycle"
mkdir --parents "$HOME/client projects/home" "$HOME/client projects-old" || exit 1

secret-tool() {
    [[ $3 != workbench-bws || -z $BWS_ACCESS_TOKEN ]] || return 1
    case $1 in
        lookup)
            [[ $2 == service && $4 == name ]] || return 1
            echo "$5" >>"$HOME/lookups"
            if [[ -n $LOCKED ]]; then
                echo 'Keyring unavailable' >&2
                return 1
            fi
            [[ -z $MISSING ]] || return 1
            case "$3/$5" in
                workbench-bws/company) echo company-token ;;
                workbench-bws/mirror) echo mirror-token ;;
                workbench-keyring/github-personal) echo private-value ;;
                *) return 1 ;;
            esac
            ;;
        store)
            case "$4/$6/$(cat)" in
                workbench-bws/company/company-token) touch "$HOME/stored" ;;
                workbench-keyring/github-personal/personal-token) touch "$HOME/personal" ;;
                *) return 1 ;;
            esac
            ;;
        *) return 1 ;;
    esac
}

bws() {
    [[ $1 == secret && $2 == get ]] || return 1
    [[ -z $INVALID ]] || return 1
    case "$BWS_ACCESS_TOKEN/$3" in
        company-token/22222222-2222-2222-2222-222222222222) echo '{"value":"setup-key"}' ;;
        "partial/$githubId" | "company-token/$githubId") echo '{"value":"client-value"}' ;;
        "mirror-token/$githubId") echo '{"value":"mirror-value"}' ;;
        *) return 1 ;;
    esac
}

export -f secret-tool bws

cat >"$HOME/sudo" <<STUB || exit 1
#!$BASH
[[ -z \$BWS_ACCESS_TOKEN && -z \$NETBIRD_SETUP_KEY ]] || exit 1
[[ ! -e "$HOME/enrolled-once" ]] || exit 1
touch "$HOME/enrolled-once" || exit 1
[[ \$* == 'netbird up --setup-key-file /dev/stdin' && \$(cat) == setup-key ]]
STUB
chmod +x "$HOME/sudo" || exit 1
ln -s "$HOME/sudo" "$HOME/netbird" || exit 1
export PATH="$HOME:$PATH"

"$hooks/secret-bws" install || fail 'Cannot read stored accounts.'
"$hooks/secret-keyring" install || fail 'Cannot read a keyring secret.'
[[ $(sort --unique "$HOME/lookups") == $'company\ngithub-personal\nmirror' ]] \
    || fail 'Incorrect lookups.'
LOCKED=1 expect_failure 'Check your keyring session' "$hooks/secret-bws" update </dev/null
MISSING=1 expect_failure 'interactive terminal' "$hooks/secret-bws" update </dev/null
expect_failure 'Unknown secret provider' "$provision" provision bws unknown
expect_failure 'interactive terminal' "$provision" provision bws company </dev/null

rotate() {
    SHELL="$BASH" script --quiet --return --command "$provision provision bws company" /dev/null
}

expect_failure 'Check the token' rotate <<<partial
[[ ! -e $HOME/stored ]] || fail 'Stored an invalid token.'
rotate <<<company-token >/dev/null || fail 'Cannot rotate the company token.'
[[ -e $HOME/stored ]] || fail 'Did not store the validated token.'

MISSING=1 SHELL="$BASH" script --quiet --return --command \
    "$hooks/secret-keyring install" /dev/null <<<personal-token >/dev/null \
    || fail 'Cannot provision a missing keyring secret.'
[[ -e $HOME/personal ]] || fail 'Missing keyring entry after install.'
rm "$HOME/personal" || exit 1

SHELL="$BASH" script --quiet --return --command \
    "$provision provision keyring github-personal" /dev/null <<<personal-token >/dev/null \
    || fail 'Cannot rotate a keyring secret.'
[[ -e $HOME/personal ]] || fail 'Did not store the keyring secret.'

export WORKBENCH_RECORDS="$HOME"
"$hooks/netbird" install || fail 'NetBird enrollment failed.'
[[ -f $HOME/enrolled-once ]] || fail 'Skipped NetBird enrollment.'
"$hooks/netbird" install || fail 'Repeated NetBird enrollment.'
LOCKED=1 "$hooks/netbird" update || fail 'NetBird should only enroll on install.'
"$hooks/client" install || fail 'Custom hook did not receive its secret.'
INVALID=1 expect_failure 'Cannot read BWS' "$hooks/client" update
LOCKED=1 "$hooks/client" clean || fail 'Cleanup requires credentials.'

credential() {
    "${1:-$bundle}/bin/gh" auth git-credential get <<<$'protocol=https\nhost=github.com\n'
}

cd "$HOME/client projects" || exit 1
[[ $(credential) == *password=client-value* ]] || fail 'Wrong work token.'
cd home || exit 1
[[ $(credential) == *password=private-value* ]] || fail 'Wrong nested profile.'
LOCKED=1 expect_failure 'provision keyring github-personal' credential
LOCKED=1 "$bundle/bin/gh" auth login --help >/dev/null || fail 'Native login requires BWS.'
[[ $(GH_TOKEN=explicit credential) == *password=explicit* ]] || fail 'Ignored GH_TOKEN.'
[[ $(GITHUB_TOKEN=other credential) == *password=other* ]] || fail 'Ignored GITHUB_TOKEN.'

cd "$HOME/client projects-old" || exit 1
before=$(cat "$HOME/lookups")
mkdir --parents "$HOME/.config/gh" || exit 1
printf 'github.com:\n    oauth_token: native\n' >"$HOME/.config/gh/hosts.yml" || exit 1
[[ $(credential) == *password=native* ]] || fail 'Did not use native credentials.'
[[ $(cat "$HOME/lookups") == "$before" ]] || fail 'Matched a partial path.'
[[ $(credential "$fallback") == *password=client-value* ]] || fail 'Ignored the default secret.'
