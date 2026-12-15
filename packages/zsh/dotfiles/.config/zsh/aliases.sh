alias d='dirs -v'
for index in {1..9}; do
    alias "$index"="cd +$index"
done
unset index

alias ls='ls --color=auto'
alias grep='grep --color=auto'
