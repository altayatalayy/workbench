#!/bin/bash
set -e
[[ $(systemd-detect-virt) == kvm && -f /vm/env && $EUID == 0 ]]
trap 'poweroff' EXIT
if [[ ! -f /rebooted ]]; then
    mkdir -p /store /nix /nix/store /upper /work
    # After the reboot, services from the store must find it at boot, as on a real machine.
    echo 9pnet_virtio >/etc/modules-load.d/workbench-vm.conf
    host=trans=virtio,version=9p2000.L,msize=512000,cache=loose,ro
    layers=lowerdir=/store,upperdir=/upper,workdir=/work
    cat >>/etc/fstab <<FSTAB
store /store 9p $host,x-systemd.requires=systemd-modules-load.service 0 0
overlay /nix/store overlay $layers,x-systemd.requires=/store 0 0
FSTAB
    mount /store
    mount /nix/store
    chown ubuntu /nix /nix/store
else
    # Healthchecks expect every service to be up. Unrelated failed units do not matter here.
    systemctl is-system-running --wait || true
fi
# shellcheck disable=SC1091
source /vm/env
uid=$(id -u ubuntu)
systemctl start "user@$uid.service"
guest=(sudo -u ubuntu env "XDG_RUNTIME_DIR=/run/user/$uid" bash "${generation:?}/guest.sh")
if [[ ${mode:?} == shell ]]; then
    systemctl mask --runtime --now serial-getty@ttyS0.service
    setsid --wait --ctty "${guest[@]}" </dev/ttyS0 >/dev/ttyS0 2>&1
else
    "${guest[@]}"
fi
if [[ -f /run/user/$uid/reboot ]]; then
    touch /rebooted
    trap - EXIT
    systemctl reboot
    exit 0
fi
echo WORKBENCH_VM_PASSED
