#!/bin/bash

[[ $1 == --profile && $3 == --set ]] || exit 1
ln --symbolic --force --no-target-directory "$4" "$2-1-link" || exit 1
ln --symbolic --force --no-target-directory "${2##*/}-1-link" "$2"
