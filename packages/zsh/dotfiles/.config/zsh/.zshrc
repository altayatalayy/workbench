mkdir --parents "$XDG_CACHE_HOME" || return 1
source "$ZDOTDIR/aliases.sh" || return 1

if [[ -t 0 && -t 1 && -o zle ]]; then
    workbench_hook=$(fzf --zsh) || return 1
    eval "$workbench_hook" || return 1
fi
if command -v direnv >/dev/null; then
    workbench_hook=$(direnv hook zsh) || return 1
    eval "$workbench_hook" || return 1
fi
unset workbench_hook

fpath=("$ZDOTDIR/functions" "$WORKBENCH/share/zsh/site-functions" $fpath)
if command -v bw >/dev/null; then
    autoload -Uz unlock_vault
fi
if command -v tmux >/dev/null; then
    autoload -Uz tmux_sessions
fi
autoload -Uz vcs_info compinit

zstyle ':vcs_info:*' enable git
zstyle ':vcs_info:git:*' formats '%b'
setopt prompt_subst

set_prompt() {
    vcs_info
    PROMPT='%B%(?.%F{#31748f}➜.%F{#eb6f92}➜)%f  '
    if [[ -n $VIRTUAL_ENV ]]; then
        PROMPT+='(${VIRTUAL_ENV:t}) '
    fi

    if [[ -n $vcs_info_msg_0_ ]]; then
        PROMPT+='%F{#31748f}%1~ %f%F{#9ccfd8}git:(%F{#eb6f92}${vcs_info_msg_0_}%F{#9ccfd8})'
    else
        PROMPT+='%F{#9ccfd8}%1~'
    fi
    PROMPT+='%f%b '
}
precmd_functions+=(set_prompt)

setopt AUTO_PUSHD PUSHD_IGNORE_DUPS PUSHD_SILENT

bindkey -v
KEYTIMEOUT=1
bindkey '^?' backward-delete-char

zmodload zsh/complist || return 1
bindkey -M menuselect h vi-backward-char
bindkey -M menuselect k vi-up-line-or-history
bindkey -M menuselect l vi-forward-char
bindkey -M menuselect j vi-down-line-or-history

compinit -d "$XDG_CACHE_HOME/zcompdump" || return 1
_comp_options+=(globdots)

zle-keymap-select() {
    if [[ $KEYMAP == vicmd ]]; then
        printf '\e[2 q'
    else
        printf '\e[6 q'
    fi
}
zle -N zle-keymap-select
zle -N zle-line-init zle-keymap-select

autoload -Uz edit-command-line
zle -N edit-command-line
bindkey -M vicmd v edit-command-line

autoload -Uz select-bracketed select-quoted
zle -N select-quoted
zle -N select-bracketed

for km in viopp visual; do
    bindkey -M "$km" -- '-' vi-up-line-or-history
    for c in {a,i}${(s..)^:-\'\"\`\|,./:;=+@}; do
        bindkey -M "$km" "$c" select-quoted
    done
    for c in {a,i}${(s..)^:-'()[]{}<>bB'}; do
        bindkey -M "$km" "$c" select-bracketed
    done
done

autoload -Uz surround
zle -N delete-surround surround
zle -N add-surround surround
zle -N change-surround surround
bindkey -M vicmd cs change-surround
bindkey -M vicmd ds delete-surround
bindkey -M vicmd ys add-surround
bindkey -M visual S add-surround

if [[ -f $ZDOTDIR/local.zsh ]]; then
    source "$ZDOTDIR/local.zsh" || return 1
fi

[[ -o zle ]] || return 0
source "$WORKBENCH/share/zsh-autosuggestions/zsh-autosuggestions.zsh" || return 1
source "$WORKBENCH/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
