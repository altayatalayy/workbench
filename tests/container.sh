#!/usr/bin/env bash

script_dir=$(dirname -- "$0") || exit 1
cd -- "$script_dir/.." || exit 1
source lifecycle/common.sh || exit 1
require_tools nix docker

case ${1:-offline} in
    offline) suite=tests/ubuntu.sh network=none ;;
    online) suite=tests/online.sh network=bridge ;;
    *) fail 'Usage: bash tests/container.sh [offline | online]' ;;
esac

generations=$(nix build --no-link --print-out-paths .#checks.x86_64-linux.ubuntu) \
    || fail 'Cannot build the test generations.'
args=(--env "changed=$generations/changed")
bundle="$generations/initial"
[[ $network == none ]] || bundle="$generations/online"

for action in install update uninstall; do
    output=".#checks.x86_64-linux.$action"
    path=$(nix build --no-link --print-out-paths "$output") || fail "Cannot build $output."
    args+=(--env "$action=$path/bin/workbench-$action")
done

docker build --tag workbench-test:26.04 tests || fail "Cannot build the test image."

docker run --rm --network="$network" --user=1000:1000 --cap-drop=ALL \
    --security-opt=no-new-privileges --env HOME=/tmp/workbench-test \
    --volume /nix/store:/nix/store:ro \
    --volume "$PWD/flake.nix:/repo/flake.nix:ro" \
    --volume "$PWD/bootstrap.sh:/repo/bootstrap.sh:ro" \
    --volume "$PWD/templates:/repo/templates:ro" \
    --volume "$PWD/lifecycle:/repo/lifecycle:ro" \
    --volume "$PWD/tests:/repo/tests:ro" \
    --workdir /repo --env "bundle=$bundle" "${args[@]}" workbench-test:26.04 bash "$suite" \
    || fail "The $suite lifecycle test failed."
