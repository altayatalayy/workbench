#!/usr/bin/env bash

root=$(dirname -- "$0") || exit 1
cd -- "$root" || exit 1
source lifecycle/common.sh || exit 1

check_user
source platforms/host.sh || fail 'Cannot load the platform checks.'

export PATH="/nix/var/nix/profiles/default/bin:$HOME/.nix-profile/bin:$PATH"

if ! command -v nix >/dev/null; then
    require_tools bash mktemp rm sha256sum sudo
    prepare_bootstrap

    sudo --validate || fail 'The Nix daemon installer requires sudo access.'
    installer=$(mktemp) || fail 'Cannot create the Nix installer file.'
    trap 'rm --force -- "$installer"' EXIT

    url=https://releases.nixos.org/nix/nix-2.31.2/install
    digest=078e2ffeddf6a9c1f22adf41458ccc46a58bb26911a9e01579645314f9982994

    curl --fail --silent --show-error --location --output "$installer" "$url" \
        || fail "Cannot download $url."
    sha256sum --check <<<"$digest  $installer" || fail 'Nix installer checksum mismatch.'
    bash "$installer" --daemon --yes || fail 'Nix daemon installation failed.'
    require_tools nix
fi

flakes_enabled() {
    local features
    features=$(nix config show experimental-features) || return 1
    [[ " $features " == *" flakes "* ]]
}

if ! flakes_enabled 2>/dev/null; then
    # Check that Nix can read its configuration before editing it.
    nix --extra-experimental-features nix-command config show experimental-features >/dev/null \
        || fail 'Cannot read the Nix configuration.'

    require_tools mkdir
    config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/nix"
    mkdir --parents "$config_dir" || fail "Cannot create $config_dir."
    printf '\nextra-experimental-features = nix-command flakes\n' >>"$config_dir/nix.conf" \
        || fail "Cannot enable flakes in $config_dir/nix.conf."

    flakes_enabled || fail "Check that Nix reads $config_dir/nix.conf."
fi

nix store ping || fail 'Check the Nix daemon and your access to the Nix store.'
echo 'Open a new login shell and run nix run .#install from the Workbench checkout.'
