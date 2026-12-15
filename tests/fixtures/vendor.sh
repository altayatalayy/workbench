#!/bin/bash

name=${0##*/}
[[ $1 == update && $name != "$FAIL_CLI" ]] || exit 1
echo "$name" >>"$HOME/actions"
