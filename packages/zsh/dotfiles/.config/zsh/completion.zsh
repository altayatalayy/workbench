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

zstyle ':completion:*' matcher-list '' 'm:{a-zA-Z}={A-Za-z}'
if [[ -o zle ]]; then
    zstyle ':completion:*' menu no
    source "$WORKBENCH/share/fzf-tab/fzf-tab.zsh" || return 1
fi
