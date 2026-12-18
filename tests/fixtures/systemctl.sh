#!/bin/bash

if [[ $1 == --user ]]; then
    shift
    case $1 in
        show-environment | daemon-reload) exit 0 ;;
        restart)
            [[ $2 != "$FAIL_UNIT" ]] || exit 1
            [[ -f $HOME/.config/systemd/user/$2 ]] || exit 1
            echo "restart $2" >>"$HOME/services" || exit 1
            touch "$HOME/active-$2"
            ;;
        stop) rm --force "$HOME/active-$2" ;;
        is-active) [[ -e $HOME/active-${!#} ]] ;;
        *) exit 1 ;;
    esac
else
    [[ -f $HOME/enabled-${!#} ]]
fi
