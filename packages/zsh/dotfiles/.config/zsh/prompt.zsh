autoload -Uz vcs_info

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
