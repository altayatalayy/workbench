#!/usr/bin/env bash

script_dir=$(dirname -- "$0") || exit 1
cd -- "$script_dir/.." || exit 1
source lifecycle/common.sh || exit 1
require_tools nix docker

bundle=$(nix build --no-link --print-out-paths .#default) || fail 'Cannot build Workbench.'
args=()
for action in install update uninstall; do
    output=".#checks.x86_64-linux.$action"
    path=$(nix build --no-link --print-out-paths "$output") || fail "Cannot build $output."
    args+=(--env "$action=$path/bin/workbench-$action")
done

docker build --tag workbench-test:26.04 - <tests/Dockerfile || fail "Cannot build the test image."

docker run --rm --network=none --user=1000:1000 --cap-drop=ALL \
    --security-opt=no-new-privileges --env HOME=/tmp/workbench-test \
    --volume /nix/store:/nix/store:ro \
    --volume "$PWD/bootstrap.sh:/repo/bootstrap.sh:ro" \
    --volume "$PWD/platforms:/repo/platforms:ro" \
    --volume "$PWD/packages:/repo/packages:ro" \
    --volume "$PWD/lifecycle:/repo/lifecycle:ro" \
    --volume "$PWD/tests:/repo/tests:ro" \
    --workdir /repo --env "bundle=$bundle" "${args[@]}" workbench-test:26.04 bash tests/ubuntu.sh \
    || fail 'Ubuntu 26.04 lifecycle test failed.'
