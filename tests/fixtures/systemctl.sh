#!/bin/bash

if [[ $1 == --user ]]; then
    shift
    case $1 in
        show-environment) exit 0 ;;
        daemon-reload) echo reload >>"$HOME/reloads" ;;
        start)
            [[ $2 != "$FAIL_UNIT" ]] || exit 1
            [[ -f $HOME/.config/systemd/user/$2 && -s $HOME/reloads ]] || exit 1
            [[ -e $HOME/active-$2 ]] || echo "$2" >>"$HOME/services" || exit 1
            touch "$HOME/active-$2"
            ;;
        stop) rm --force "${@/#/$HOME/active-}" ;;
        show) [[ -e $HOME/active-${!#} ]] && echo active || echo inactive ;;
        is-active) [[ -e $HOME/active-${!#} ]] ;;
        *) exit 1 ;;
    esac
else
    [[ -f $HOME/enabled-${!#} ]]
fi
