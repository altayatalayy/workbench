# shellcheck shell=bash
# Boot a disposable Ubuntu VM and run the guest.sh from a generation bundle.
run_vm() (
    local mode=$1 network=$2 version=$3 generation release date digest
    generation=$(realpath "$4")
    case $version in
        20.04)
            release=focal
            date=20250624
            digest=18f2977d77dfea1b74aee14533bd21c34f789139e949c57023b7364894b7e5e9
            ;;
        22.04)
            release=jammy
            date=20261216
            digest=9d01286c70ac21a4ba3753e207d972644c4da213d1e71daa26e5544e94a25c91
            ;;
        24.04)
            release=noble
            date=20261215
            digest=8b30889c4dd7210ebb9a875fb57ea0a678064afcbeea2c73fc921352dacf8757
            ;;
        26.04)
            release=resolute
            date=20261212
            digest=3deac6366b7ab3a2f0c60e96292362ec707ea245c8a5d3cbdff02f5afaa6f1c0
            ;;
        *) fail "No Ubuntu image for $version." ;;
    esac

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

    local log="$cache/$release-$mode.log" image="$cache/$digest.img"
    local nic=user,model=virtio-net-pci
    [[ $network == online ]] || nic+=,restrict=on
    if [[ ! -f $image ]]; then
        curl --fail --location --retry 3 --output "$tmp/download" \
            "https://cloud-images.ubuntu.com/$release/$date/$release-server-cloudimg-amd64.img"
        echo "$digest  $tmp/download" | sha256sum --check
        mv "$tmp/download" "$image"
    fi
    echo "$digest  $image" | sha256sum --check
    echo "Testing Ubuntu $version. Console log in $log"
    printf 'generation=%q platform=ubuntu-%q nix_bin=%q mode=%q network=%q\n' \
        "$generation" "$version" "$nix_bin" "$mode" "$network" >"$share/env"
    nix-store --query --requisites "$generation" >"$tmp/paths"
    xargs nix-store --dump-db <"$tmp/paths" >"$share/db"
    qemu-img create -q -f qcow2 -F qcow2 -b "$image" "$tmp/$release.qcow2" 16G
    local args=(
        -enable-kvm -cpu host -m 4096 -smp 4
        # The disk is discarded, so writes do not have to reach the host's disk.
        -drive "file=$tmp/$release.qcow2,if=virtio,format=qcow2,cache=unsafe"
        -drive "file=$tmp/seed.img,if=virtio,format=raw,readonly=on"
        -virtfs "local,path=/nix/store,mount_tag=store,security_model=none,readonly=on"
        -virtfs "local,path=$share,mount_tag=vm,security_model=none,readonly=on"
        -nic "$nic" -display none
    )
    if [[ $mode == shell ]]; then
        # The monitor multiplexer passes Ctrl-C to the guest. Ctrl-A X still ends the VM.
        qemu-system-x86_64 "${args[@]}" -serial mon:stdio | tee "$log"
    else
        timeout --foreground 30m qemu-system-x86_64 "${args[@]}" -serial stdio \
            >"$log" 2>&1 || fail "VM failed. See $log."
    fi
    grep --quiet 'WORKBENCH_VM_PASSED' "$log" || fail "Guest tests failed. See $log."
    echo "Ubuntu $version passed."
)
