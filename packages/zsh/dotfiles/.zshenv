source "$HOME/.config/shell/env.sh" || return 1
ZDOTDIR="$XDG_CONFIG_HOME/zsh"
[[ -o interactive ]] || return 0

mkdir --parents "$XDG_DATA_HOME/zsh" || return 1
session=default
if [[ -n $TMUX ]]; then
    session=$(tmux display-message -p '#S') || session=default
fi
export HISTFILE="$XDG_DATA_HOME/zsh/history-${session//\//_}"
unset session

HISTSIZE=10000
SAVEHIST=10000
setopt APPEND_HISTORY SHARE_HISTORY HIST_VERIFY HIST_FIND_NO_DUPS
setopt HIST_IGNORE_DUPS HIST_SAVE_NO_DUPS HIST_IGNORE_SPACE
