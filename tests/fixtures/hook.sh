#!/bin/bash

# Every hook runs while the dotfiles are linked.
[[ -L $HOME/.config/nvim/init.lua && -d $WORKBENCH_RECORDS ]] || exit 1
[[ ${0##*/} != "$FAIL_HOOK" ]] || exit 1
echo "${0##*/} $1" >>"$HOME/actions"
