#!/usr/bin/env bash

source tests/common.sh || exit 1
require_tools jq mktemp mkdir chmod

root=$(mktemp --directory) || fail 'Cannot create test directory.'
trap 'rm --recursive --force -- "$root"' EXIT
export PATH="$root:$PATH" WORKBENCH="$root" GITHUB_SECRET_ID=sample
unset BWS_ACCESS_TOKEN GH_TOKEN GITHUB_TOKEN
secret=packages/secrets/secret.sh

mkdir "$root/bin" || fail 'Cannot prepare test profile.'
cat >"$root/secret-tool" <<STUB || exit 1
#!$BASH
[[ \$* == 'lookup service workbench-bws' && -z \$LOCKED ]] || exit 1
echo keyring
STUB
cat >"$root/bws" <<STUB || exit 1
#!$BASH
[[ \$* == 'secret get sample --output json' ]] || exit 1
case \$BWS_ACCESS_TOKEN in
    invalid) exit 1 ;;
    empty) echo '{}' ;;
    *) printf '{"value":"%s-value"}' "\$BWS_ACCESS_TOKEN" ;;
esac
STUB
printf '#!%s\nexec "%s" "%s" "$@"\n' "$BASH" "$BASH" "$PWD/$secret" \
    >"$root/bin/workbench-secret" || exit 1
cat >"$root/gh" <<STUB || exit 1
#!$BASH
[[ -z \$BWS_ACCESS_TOKEN ]] && echo "\$GH_TOKEN"
STUB
chmod +x "$root/secret-tool" "$root/bws" "$root/gh" "$root/bin/workbench-secret" || exit 1

expect_failure 'interactive terminal' bash "$secret" --provision </dev/null
LOCKED=1 expect_failure 'Set BWS_ACCESS_TOKEN' bash "$secret" sample
BWS_ACCESS_TOKEN=invalid expect_failure 'Cannot read' bash "$secret" sample
BWS_ACCESS_TOKEN=empty expect_failure 'no secret value' bash "$secret" sample

export gh="$root/gh"
[[ $(bash packages/github/gh.sh) == keyring-value ]] || fail 'Keyring lookup failed.'
export LOCKED=1 BWS_ACCESS_TOKEN=environment
[[ $(bash packages/github/gh.sh) == environment-value ]] || fail 'Environment override failed.'
export GH_TOKEN=explicit
[[ $(bash packages/github/gh.sh) == explicit ]] || fail 'Ignored the explicit GitHub token.'
