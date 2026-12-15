#!/bin/bash

[[ -z $FAIL_EDITOR ]] || exit 1
case "$*" in
    *vim.pack.update*) echo vim.pack.update ;;
    *+MasonToolsInstallSync*) echo MasonToolsInstallSync ;;
    *+MasonToolsUpdateSync*) echo MasonToolsUpdateSync ;;
    *) exit 1 ;;
esac >>"$HOME/actions"
