if [[ -t 0 && -t 1 && -o zle ]]; then
    workbench_hook=$(fzf --zsh) || return 1
    eval "$workbench_hook" || return 1
fi

if command -v direnv >/dev/null; then
    workbench_hook=$(direnv hook zsh) || return 1
    eval "$workbench_hook" || return 1
fi
unset workbench_hook
