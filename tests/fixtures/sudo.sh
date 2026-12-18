#!/bin/bash

printf '%s\n' "$@" >>"$HOME/host-log" || exit 1
case $1 in
    install)
        while (($# > 2)); do shift; done
        case $2 in
            /etc/apt/apt.conf.d/90workbench) install --mode=0644 "$1" "$HOME/apt-policy" ;;
            /etc/apt/keyrings/docker.asc | /etc/apt/keyrings/netbird.asc)
                grep --quiet 'BEGIN PGP PUBLIC KEY BLOCK' "$1"
                ;;
            /etc/apt/sources.list.d/netbird.sources) grep --quiet '^Suites: stable$' "$1" ;;
            /etc/apt/sources.list.d/docker.sources)
                # shellcheck disable=SC1091
                source /etc/os-release || exit 1
                grep --quiet --line-regexp "Suites: $VERSION_CODENAME" "$1" || exit 1
                arch=$(/usr/bin/dpkg --print-architecture) || exit 1
                grep --quiet --line-regexp "Architectures: $arch" "$1" || exit 1
                install --mode=0644 "$1" "$2"
                ;;
            *) exit 1 ;;
        esac
        ;;
    snap)
        [[ $2 == install && -e $HOME/installed-snapd ]] || exit 1
        touch "$HOME/snap-$3"
        ;;
    systemctl)
        [[ $2 == enable && $3 == --now ]] || exit 1
        touch "$HOME/enabled-$4"
        ;;
    usermod) [[ $* == "usermod --append --groups docker $(id --user --name)" ]] ;;
    apt-get) [[ $2 == update ]] ;;
    env)
        [[ $3 == apt-get && $4 == install ]] || exit 1
        shift 4
        for package in "$@"; do
            [[ $package == --* ]] || touch "$HOME/installed-$package" || exit 1
        done
        ;;
    *) exit 1 ;;
esac
