[[ -o zle ]] || return 0

# Initialize before setting our history and fzf bindings.
ZVM_INIT_MODE=sourcing
ZVM_LINE_INIT_MODE=i
source "$WORKBENCH/share/zsh-vi-mode/zsh-vi-mode.zsh" || return 1

autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search
bindkey '^[OA' up-line-or-beginning-search
bindkey '^[OB' down-line-or-beginning-search
