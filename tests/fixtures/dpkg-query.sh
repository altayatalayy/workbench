#!/bin/bash

package=${!#}
case $package in
    ca-certificates) ;;
    docker.io | runc) [[ -n $CONFLICTS ]] || exit 1 ;;
    *) [[ -f $HOME/installed-$package ]] || exit 1 ;;
esac
echo installed
