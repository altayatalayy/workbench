#!/bin/bash

printf '%s\n' "$@" >>"$HOME/host-log" || exit 1
case $1 in
    tee) cat >"$HOME/apt-policy" ;;
    install)
        while (($# > 2)); do shift; done
        case $2 in
            /etc/apt/keyrings/docker.asc) grep --quiet 'BEGIN PGP PUBLIC KEY BLOCK' "$1" ;;
            /etc/apt/sources.list.d/docker.sources) grep --quiet '^Suites: resolute$' "$1" ;;
            *) exit 1 ;;
        esac
        ;;
    systemctl) [[ " $* " == *" enable "* && " $* " == *" --now "* ]] ;;
    usermod) [[ $* == "usermod --append --groups docker $(id --user --name)" ]] ;;
    apt-get | env | */setcap) exit 0 ;;
    *) exit 1 ;;
esac
