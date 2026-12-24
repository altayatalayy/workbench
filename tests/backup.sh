#!/usr/bin/env bash

source tests/common.sh || exit 1
: "${backup:?}" "${restore:?}"
require_tools chmod cp flock mkdir mktemp rm sleep sqlite3 stat

root=$(mktemp --directory) || fail 'Cannot create the test directory.'
trap 'chmod --recursive u+w "$root"; rm --recursive --force -- "$root"' EXIT
export HOME="$root/home" PASSWORD=secret
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME
folder="$HOME/workbench-backups"
db=.local/share/recall/recall.db

write_data() {
    mkdir --parents "$HOME/my notes" "$HOME/.local/share/recall" || fail 'Cannot create data.'
    echo "$1" >"$HOME/my notes/a" || fail 'Cannot write notes.'
    echo "$1" >"$HOME/todo" || fail 'Cannot write a file.'
    sqlite3 "$HOME/$db" "PRAGMA journal_mode = WAL; CREATE TABLE IF NOT EXISTS sessions(name);
        DELETE FROM sessions; INSERT INTO sessions VALUES ('$1');" >/dev/null \
        || fail 'Cannot write the database.'
}

expect_data() {
    [[ $(<"$HOME/my notes/a") == "$1" && $(<"$HOME/todo") == "$1" ]] || fail "Expected notes $1."
    [[ $(sqlite3 "$HOME/$db" 'SELECT name FROM sessions') == "$1" ]] || fail "Expected session $1."
}

test_backup() {
    local output
    write_data one
    "$backup" || fail 'Cannot create the first backup.'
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
    echo 'not a database' >"$HOME/$db" || exit 1
    expect_failure 'Restored nothing' "$restore" recall <<<''
    [[ $(<"$HOME/$db") == 'not a database' ]] || fail 'Restored without confirmation.'
    "$restore" all <<<$'y\ny' || fail 'Cannot replace a damaged database.'
    expect_data two
    [[ $(<"$HOME/$db.damaged") == 'not a database' ]] || fail 'Lost the damaged database.'
}

test_copy() {
    local disk="$root/disk" copy="$root/disk/copy"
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
    HOME="$root/other" PASSWORD=other
    mkdir "$HOME" || exit 1
    "$restore" "$copy" all <<<$'secret\ny' || fail 'Cannot restore on another computer.'
    expect_data three
    chmod --recursive u+w "$copy" || exit 1
    "$backup" || fail 'Cannot start a new backup.'
    expect_failure 'different backup' "$backup" "$copy"
}

test_folder() {
    HOME="$root/unusual"
    mkdir --parents "$HOME/workbench-backups/other" || exit 1
    expect_failure 'contains other files' "$backup"
    expect_failure 'No backup in' "$restore"
}

test_lock() {
    local output
    mkdir "$root/locked" || exit 1
    flock "$folder" sleep 3 &
    sleep 1
    output=$("$backup" 2>&1) || fail "Cannot wait for the lock: $output"
    [[ $output == *'Waiting for another backup'* ]] || fail 'Ignored a running backup.'
}

for name in backup restore damaged_database lock copy folder; do
    echo "Running $name"
    ("test_$name") || fail "$name failed."
done
