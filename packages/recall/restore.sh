# shellcheck shell=bash
db="${XDG_DATA_HOME:?}/recall/recall.db"
mkdir --parents "${db%/*}"

# SQLite updates a database that Recall has open, but it cannot repair a damaged one.
if [[ -f $db && $(sqlite3 "$db" '.timeout 5000' 'PRAGMA quick_check' 2>/dev/null) != ok ]]; then
    mv --no-target-directory "$db" "$db.damaged"
    rm --force "$db-wal" "$db-shm"
    echo "Kept the damaged database in $db.damaged."
fi
sqlite3 "$db" '.timeout 5000' '.restore recall.db'
