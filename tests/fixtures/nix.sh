#!/bin/bash

case $1 in
    --extra-experimental-features) [[ $2 == nix-command ]] ;;
    config)
        config="$HOME/.config/nix/nix.conf"
        [[ -f $config ]] || exit 1
        features=$(sed --quiet 's/^ *extra-experimental-features *= *//p' "$config") || exit 1
        [[ " $features " == *" nix-command "* ]] || exit 1
        echo "$features"
        ;;
    store) [[ $2 == ping ]] ;;
    build)
        if [[ $* == 'build --no-link --print-out-paths nixpkgs#gitMinimal' ]]; then
            echo "${bundle:?}"
            exit 0
        fi
        if [[ $2 == .#default && $3 == --out-link && $5 == --print-out-paths ]]; then
            echo "${candidate:-$bundle}"
            exit 0
        fi
        [[ $2 == "${candidate:-$bundle}" && $3 == --no-link && $4 == --profile ]] || exit 1
        profile=$5
        ln --symbolic --force --no-target-directory "$2" "$profile-1-link" || exit 1
        ln --symbolic --force --no-target-directory profile-1-link "$profile" || exit 1
        echo 'nix build' >>"$HOME/actions"
        ;;
    profile)
        [[ $2 == wipe-history && $3 == --profile ]] || exit 1
        [[ $4 == "$HOME/.local/state/workbench/profile" ]] || exit 1
        echo 'profile wipe-history' >>"$HOME/actions"
        ;;
    flake)
        if [[ $* == 'flake init --template github:altayatalayy/workbench#desktop' ]]; then
            cp --recursive /repo/templates/desktop/. . || exit 1
            [[ $FAIL_INIT != 1 ]] || exit 1
            exit 0
        fi
        [[ $2 == update ]] || exit 1
        echo 'flake update' >>"$HOME/actions"
        ;;
    *) exit 1 ;;
esac
