#!/bin/bash

[[ -z $SNAP_DOWN && $1 == list ]] || exit 1
[[ -z $2 || -f $HOME/snap-$2 ]]
