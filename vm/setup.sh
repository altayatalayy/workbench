# shellcheck shell=bash
# Guest scripts source this file to apply a host-built configuration without its checkout.
[[ $(systemd-detect-virt) == kvm && $HOME == /home/ubuntu ]] || exit 1
# shellcheck disable=SC1091
source /vm/env
trap 'echo "Guest test failed at $BASH_SOURCE:$LINENO: $BASH_COMMAND" >&2' ERR
export NIX_CONFIG='experimental-features = nix-command flakes
sandbox = false
substituters ='
export PATH="${nix_bin:?}:$PATH"
export state="$HOME/.local/state/workbench"
export profile="$state/profile"
export apply="${generation:?}/bin/apply"
export check="$generation/bin/check"
export healthcheck="$generation/bin/healthcheck"
export uninstall="$generation/bin/uninstall"
export DBUS_SESSION_BUS_ADDRESS="unix:path=${XDG_RUNTIME_DIR:?}/bus"

# A desktop session starts and unlocks the keyring at login. Run this after every boot.
start_keyring() {
    printf password | "$generation/bin/gnome-keyring-daemon" --unlock --components=secrets \
        --daemonize
}

# Activate a bundle through the same Nix profile commands as a real configuration.
select_generation() {
    local bundle
    bundle=$(realpath "$generation/$1")
    cat >flake.nix <<NIX
{
  outputs = { self }: {
    packages.x86_64-linux.default = builtins.derivation {
      name = "$1";
      system = "x86_64-linux";
      builder = "/bin/sh";
      args = [ "-c" "/bin/ln -s $bundle \$out" ];
    };
  };
}
NIX
}

# The guest script runs again after the reboot, with /rebooted in place.
request_reboot() {
    touch "$XDG_RUNTIME_DIR/reboot"
}

mkdir --parents "$HOME/config"
cd "$HOME/config" || exit 1
if [[ ! -f /rebooted ]]; then
    mkdir --parents /nix/var/nix
    nix-store --load-db </vm/db
    [[ ! -d /vm/overrides ]] || cp --recursive /vm/overrides .
    select_generation initial
fi
