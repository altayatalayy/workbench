mkdir --parents "$XDG_CACHE_HOME" || return 1

fpath=("$WORKBENCH/share/zsh/site-functions" $fpath)
autoload -Uz compinit
compinit -d "$XDG_CACHE_HOME/zcompdump" || return 1
_comp_options+=(globdots)
