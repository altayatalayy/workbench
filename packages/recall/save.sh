# shellcheck shell=bash
db="${XDG_DATA_HOME:?}/recall/recall.db"
if [[ -f $db ]]; then
    sqlite3 -readonly "$db" '.timeout 5000' '.backup recall.db'
fi
