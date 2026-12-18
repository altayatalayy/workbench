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

system=$(nix eval --impure --raw --expr builtins.currentSystem) || fail 'Cannot detect system.'
generations=$(nix build --no-link --print-out-paths ".#checks.$system.ubuntu") \
    || fail 'Cannot build the test generations.'
args=()

for action in install update uninstall; do
    output=".#checks.$system.$action"
    path=$(nix build --no-link --print-out-paths "$output") || fail "Cannot build $output."
    args+=(--env "$action=$path/bin/workbench-$action")
done

for release in "$generations"/ubuntu-*; do
    platform=${release##*/}
    version=${platform#ubuntu-}
    image="workbench-test:$version"
    bundle="$release/initial"
    [[ $network == none ]] || bundle="$release/online"

    docker build --build-arg "RELEASE=$version" --tag "$image" tests \
        || fail "Cannot build $image."

    docker run --rm --network="$network" --user=1000:1000 --cap-drop=ALL \
        --security-opt=no-new-privileges --env HOME=/tmp/workbench-test \
        --tmpfs /etc/apt/sources.list.d:uid=1000,mode=0755 \
        --volume /nix/store:/nix/store:ro \
        --volume "$PWD/flake.nix:/repo/flake.nix:ro" \
        --volume "$PWD/bootstrap.sh:/repo/bootstrap.sh:ro" \
        --volume "$PWD/templates:/repo/templates:ro" \
        --volume "$PWD/lifecycle:/repo/lifecycle:ro" \
        --volume "$PWD/tests:/repo/tests:ro" \
        --env "platform=$platform" --env "bundle=$bundle" --env "changed=$release/changed" \
        --workdir /repo "${args[@]}" "$image" bash "$suite" \
        || fail "The $platform lifecycle test failed."
done
