#!/usr/bin/env bash
set -eo pipefail
cd "$(dirname "$0")/.."
source lifecycle/common.sh
source vm/run.sh

mode=standard network=offline check=ubuntu
if [[ ${1-} == --full ]]; then
    shift
    mode=full network=online check=ubuntu-full
fi
(($# <= 1)) || fail 'Specify only one release or --all.'
generations=$(nix build --no-link --print-out-paths ".#checks.x86_64-linux.$check")
selected=("$generations"/*)
if [[ -z ${1-} && $mode == full ]]; then
    selected=("${selected[-1]}")
elif [[ -n ${1-} && $1 != --all ]]; then
    selected=("$generations/ubuntu-$1")
    [[ -d ${selected[0]} ]] || fail 'Usage: nix run .#test -- [--full] [--all|RELEASE]'
fi

test_generation() {
    local generation=$1 platform=${1##*/} image
    image=$(nix build --no-eval-cache --no-link --print-out-paths \
        ".#legacyPackages.x86_64-linux.vmImages.\"$platform\"")
    run_vm "$mode" "$network" "$platform" "$generation" "$image"
}

export mode network vm_dir=$PWD/vm
export -f fail require_tools run_vm test_generation
# The quotes delay expansion until each child shell runs.
# shellcheck disable=SC2016
printf '%s\0' "${selected[@]}" | xargs --null --max-args=1 --max-procs=4 \
    bash -eo pipefail -c 'test_generation "$1"' bash
