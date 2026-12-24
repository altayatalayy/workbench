# shellcheck shell=bash
record() {
    [[ -L $HOME/.zshenv && -d $WORKBENCH_RECORDS ]] || return 1
    [[ ${NAME:?} != "$FAIL_HOOK" ]] || return 1
    echo "$NAME $1" >>"$HOME/actions"
}

install() { record install; }
clean() { record clean; }
