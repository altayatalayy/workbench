if [[ -t 0 && -t 1 && -o zle ]]; then
    if (( $+commands[fd] )); then
        export FZF_CTRL_T_COMMAND='fd --type file --hidden --exclude .git'
        export FZF_ALT_C_COMMAND='fd --type directory --hidden --exclude .git'
    fi
    if (( $+commands[bat] )); then
        export FZF_CTRL_T_OPTS="--preview 'bat --color=always --line-range=:200 -- {}'"
    fi

    workbench_hook=$(fzf --zsh) || return 1
    eval "$workbench_hook" || return 1
fi

if command -v direnv >/dev/null; then
    workbench_hook=$(direnv hook zsh) || return 1
    eval "$workbench_hook" || return 1
fi
unset workbench_hook
