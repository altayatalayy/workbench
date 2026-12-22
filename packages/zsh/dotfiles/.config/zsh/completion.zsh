mkdir --parents "$XDG_CACHE_HOME" || return 1

typeset -U fpath
fpath=(
    "$WORKBENCH/share/zsh/site-functions"
    /nix/var/nix/profiles/default/share/zsh/site-functions(N/)
    /usr/share/zsh/vendor-completions(N/)
    $fpath
)
autoload -Uz compinit
compinit -d "$XDG_CACHE_HOME/zcompdump-$ZSH_VERSION" || return 1
_comp_options+=(globdots)

zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list '' 'm:{a-zA-Z}={A-Za-z}'
zmodload zsh/complist || return 1
bindkey -M menuselect h vi-backward-char
bindkey -M menuselect k vi-up-line-or-history
bindkey -M menuselect l vi-forward-char
bindkey -M menuselect j vi-down-line-or-history
bindkey -M menuselect '^[[Z' reverse-menu-complete
