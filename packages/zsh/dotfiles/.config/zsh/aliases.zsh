setopt AUTO_PUSHD PUSHD_IGNORE_DUPS PUSHD_SILENT

alias d='dirs -v'
for index in {1..9}; do
    alias "$index"="cd +$index"
done
unset index

alias ls='ls --color=auto'
alias grep='grep --color=auto'

if (( $+commands[eza] )); then
    alias ll='eza --long --git'
    alias la='eza --long --git --all'
fi
