mkdir --parents "$XDG_DATA_HOME/zsh" || return 1
session=default
if [[ -n $TMUX ]]; then
    # TMUX holds the server PID. Its own binary still matches it after a tmux upgrade.
    session=$("/proc/${${TMUX#*,}%%,*}/exe" display-message -p '#S') || session=default
fi
typeset +x HISTFILE="$XDG_DATA_HOME/zsh/history-${session//\//_}"
unset session

HISTSIZE=60000
SAVEHIST=50000
setopt APPEND_HISTORY SHARE_HISTORY HIST_VERIFY HIST_FIND_NO_DUPS
setopt HIST_IGNORE_DUPS HIST_SAVE_NO_DUPS HIST_IGNORE_SPACE
setopt HIST_EXPIRE_DUPS_FIRST HIST_REDUCE_BLANKS HIST_NO_STORE
