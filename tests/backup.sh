#!/usr/bin/env bash

source tests/common.sh || exit 1
: "${backup:?}" "${restore:?}"
require_tools chmod flock grep mkdir mktemp rm sleep sqlite3 stat

root=$(mktemp --directory) || fail 'Cannot create the test directory.'
trap 'chmod --recursive u+w "$root"; rm --recursive --force -- "$root"' EXIT
export PASSWORD=secret
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME
db=.local/share/recall/recall.db

write_data() {
    mkdir --parents "$HOME/my notes" "$HOME/.local/share/recall" || fail 'Cannot create data.'
    echo "$1" >"$HOME/my notes/a" || fail 'Cannot write notes.'
    echo "$1" >"$HOME/todo" || fail 'Cannot write a file.'
    sqlite3 "$HOME/$db" "PRAGMA journal_mode = WAL; CREATE TABLE IF NOT EXISTS sessions(name);
        DELETE FROM sessions; INSERT INTO sessions VALUES ('$1');" >/dev/null \
        || fail 'Cannot write the database.'
}

# Usage: create_backups STATE...
create_backups() {
    local state
    for state in "$@"; do
        write_data "$state"
        "$backup" || fail "Cannot back up $state."
    done
}

expect_data() {
    [[ $(<"$HOME/my notes/a") == "$1" && $(<"$HOME/todo") == "$1" ]] || fail "Expected notes $1."
    [[ $(sqlite3 "$HOME/$db" 'SELECT name FROM sessions') == "$1" ]] || fail "Expected session $1."
}

test_backup() {
    local output
    WORKBENCH_PROFILE="" RESTIC_PASSWORD=caller PASSWORD="" \
        expect_failure 'Secret fixture/backup is empty' "$backup"
    create_backups one
    [[ $(stat --format=%a "$folder") == 700 ]] || fail 'Other users can read the backup.'

    write_data two
    if output=$(BREAK_SAVE=1 "$backup" 2>&1); then
        fail 'Ignored a failed package.'
    fi
    [[ $output == *'Cannot save broken'* && $output == *'recall: saved'* ]] \
        || fail "Expected the other packages to be saved: $output"
}

test_restore() {
    local output
    create_backups one two
    output=$("$restore" </dev/null) || fail 'Cannot list the backup.'
    [[ $output == *notes* && $output == *recall* ]] || fail "Incomplete list: $output"
    expect_failure 'Unknown package other' "$restore" other
    expect_failure 'No copy of broken' "$restore" broken
    expect_failure 'Choose a number' "$restore" notes <<<9
    expect_data two

    # Restoring keeps the permissions of parent directories and files outside the backup.
    chmod 750 "$HOME/.local" || exit 1
    echo new >"$HOME/my notes/b" || exit 1
    write_data damaged
    "$restore" notes <<<2 || fail 'Cannot restore older notes.'
    "$restore" recall <<<2 || fail 'Cannot restore an older database.'
    expect_data one
    [[ $(<"$HOME/my notes/b") == new ]] || fail 'Removed a newer file.'
    [[ $(stat --format=%a "$HOME/.local") == 750 ]] || fail 'Changed a parent directory.'

    # The newest copy is the default, not the state saved before a restore.
    "$restore" all <<<y || fail 'Cannot restore everything.'
    expect_data two
    output=$("$restore" notes <<<1) || fail 'Cannot undo a restore.'
    [[ $output == *'before restore'* ]] || fail "Missing the previous state: $output"
}

test_damaged_database() {
    create_backups two
    echo 'not a database' >"$HOME/$db" || exit 1
    expect_failure 'Restored nothing' "$restore" recall <<<''
    [[ $(<"$HOME/$db") == 'not a database' ]] || fail 'Restored without confirmation.'
    "$restore" all <<<$'y\ny' || fail 'Cannot replace a damaged database.'
    expect_data two
    [[ $(<"$HOME/$db.damaged") == 'not a database' ]] || fail 'Lost the damaged database.'
}

test_copy() {
    local disk="$HOME/disk" copy="$HOME/disk/copy"
    create_backups two
    mkdir --parents "$disk/photos" || exit 1
    echo photo >"$disk/photos/a" || exit 1

    expect_failure 'Usage' "$backup" copy
    expect_failure 'Add a new folder name' "$backup" "$disk"
    expect_failure 'Add a new folder name' "$backup" "$disk/photos/"
    expect_failure 'outside its own folder' "$backup" "$folder/copy"
    expect_failure 'Cannot find' "$backup" "$disk/missing/copy"

    "$backup" "$copy" || fail 'Cannot copy the backup.'
    write_data three
    "$backup" "$copy" || fail 'Cannot replace an older copy.'
    [[ $(echo "$disk"/*) == "$copy $disk/photos" ]] || fail 'Left temporary files on the disk.'

    # Restore a read-only copy on another computer, which has its own backup and password.
    chmod --recursive a-w "$copy" || exit 1
    HOME="$HOME/other" PASSWORD=other
    mkdir "$HOME" || exit 1
    "$restore" "$copy" all <<<$'secret\ny' || fail 'Cannot restore on another computer.'
    expect_data three
    chmod --recursive u+w "$copy" || exit 1
    "$backup" || fail 'Cannot start a new backup.'
    expect_failure 'different backup' "$backup" "$copy"
}

test_folder() {
    mkdir --parents "$HOME/.local/share/workbench/backups/other" || exit 1
    expect_failure 'contains other files' "$backup"
    expect_failure 'No backup in' "$restore"
}

test_lock() {
    local log="$HOME/log" pid
    create_backups one
    exec 8<"$folder" || exit 1
    flock 8 || fail 'Cannot lock the backup.'
    "$backup" >"$log" 2>&1 8<&- &
    pid=$!
    until grep --quiet 'Waiting for another backup' "$log"; do
        kill -0 "$pid" 2>/dev/null || fail 'Ignored a running backup.'
        sleep 0.1
    done
    flock --unlock 8 || fail 'Cannot release the lock.'
    wait "$pid" || fail "Cannot continue after waiting: $(<"$log")"
}

start_test() {
    local name=$1
    export HOME="$root/$name"
    folder="$HOME/.local/share/workbench/backups"
    mkdir "$HOME" || fail 'Cannot create the test home.'
    ("$name") >"$root/$name.log" 2>&1 &
    tests[$name]=$!
}

# Restic derives its key again for every command, so run the tests at the same time.
declare -A tests
start_test test_backup
start_test test_restore
start_test test_damaged_database
start_test test_copy
start_test test_folder
start_test test_lock

failed=0
for name in "${!tests[@]}"; do
    wait "${tests[$name]}" && continue
    printf '%s failed:\n%s\n' "$name" "$(<"$root/$name.log")" >&2
    failed=1
done
((failed == 0)) || fail 'Some backup tests failed.'
