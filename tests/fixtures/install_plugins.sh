#!/bin/bash

shell=$(tmux show-options -gv default-shell) || exit 1
[[ $shell == "$HOME/.local/state/workbench/profile/bin/zsh" ]] || exit 1
echo "${0##*/}" >>"$HOME/actions"
