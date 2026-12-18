# shellcheck shell=bash
record() {
    [[ -L $HOME/.config/nvim/init.lua && -d $WORKBENCH_RECORDS ]] || return 1
    [[ ${NAME:?} != "$FAIL_HOOK" ]] || return 1
    echo "$NAME $1" >>"$HOME/actions"
}

install() { record install; }
update() { record update; }
clean() { record clean; }
