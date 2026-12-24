# shellcheck shell=bash
# Boot a disposable VM and run the guest.sh from a generation bundle.
# Usage: run_vm MODE NETWORK PLATFORM GENERATION IMAGE
run_vm() (
    local mode=$1 network=$2 platform=$3 generation image=$5
    generation=$(realpath "$4")

    [[ -c /dev/kvm ]] || fail 'KVM is unavailable. Check virtualization support.'
    [[ -r /dev/kvm && -w /dev/kvm ]] || fail 'Your user needs read and write access to /dev/kvm.'
    require_tools nix nix-store

    cache="${XDG_CACHE_HOME:-$HOME/.cache}/workbench-vm"
    mkdir --parents "$cache"
    # Guest disks can outgrow a /tmp that lives in memory.
    tmp=$(mktemp --directory "$cache/run.XXXXXXXX")
    trap 'rm --recursive --force -- "$tmp"' EXIT
    share="$tmp/share"
    mkdir "$share"
    cp "${vm_dir:?}"/{seed.sh,setup.sh} "$share/"
    [[ ! -d overrides ]] || cp --recursive overrides "$share/"
    nix_bin=$(dirname "$(realpath "$(command -v nix)")")
    cloud-localds --network-config="$vm_dir/network-config" "$tmp/seed.img" "$vm_dir/cloud-config"

    local log="$cache/$platform-$mode.log"
    local nic=user,model=virtio-net-pci
    [[ $network == online ]] || nic+=,restrict=on
    echo "Testing $platform. Console log in $log"
    printf 'generation=%q platform=%q nix_bin=%q mode=%q network=%q\n' \
        "$generation" "$platform" "$nix_bin" "$mode" "$network" >"$share/env"
    nix-store --query --requisites "$generation" >"$tmp/paths"
    xargs nix-store --dump-db <"$tmp/paths" >"$share/db"
    qemu-img create -q -f qcow2 -F qcow2 -b "$image" "$tmp/disk.qcow2" 16G
    local args=(
        -enable-kvm -cpu host -m 4096 -smp 4
        # The disk is discarded, so writes do not have to reach the host's disk.
        -drive "file=$tmp/disk.qcow2,if=virtio,format=qcow2,cache=unsafe"
        -drive "file=$tmp/seed.img,if=virtio,format=raw,readonly=on"
        -virtfs "local,path=/nix/store,mount_tag=store,security_model=none,readonly=on"
        -virtfs "local,path=$share,mount_tag=vm,security_model=none,readonly=on"
        -nic "$nic" -display none
    )
    if [[ $mode == vm ]]; then
        # The monitor multiplexer passes Ctrl-C to the guest. Ctrl-A X still ends the VM.
        qemu-system-x86_64 "${args[@]}" -serial mon:stdio | tee "$log"
    else
        timeout --foreground 30m qemu-system-x86_64 "${args[@]}" -serial stdio \
            >"$log" 2>&1 || fail "VM failed. See $log."
    fi
    grep --quiet 'WORKBENCH_VM_PASSED' "$log" || fail "Guest tests failed. See $log."
    echo "$platform passed."
)
