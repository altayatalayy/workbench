# shellcheck shell=bash
: "${target:?}" "${source:?}" "${mode:?}" "${root:?}" "${activation?}"
unit=${target##*/}

# A root pins the exact bytes installed, including any referenced store programs.
# Keep both versions until a replacement succeeds.
commit_file() {
    sudo mv --force --no-target-directory "$root.pending" "$root" || fail "Cannot pin $target."
}

install() {
    check_system_file "$target" "$root" || exit 1

    # An interrupted update may have installed an intermediate generation.
    if [[ -L $root.pending && ! $root.pending -ef $source ]]; then
        if cmp --silent "$target" "$root.pending"; then
            commit_file
        else
            sudo rm --force -- "$root.pending" || fail "Cannot clear the old pin for $target."
        fi
    fi

    if [[ ! -f $target || ! $root -ef $source ||
        $(stat --format '%u:%g:%a' "$target") != "0:0:${mode#0}" ]]; then
        sudo ln --symbolic --force --no-target-directory "$source" "$root.pending" \
            || fail "Cannot pin $source."
        sudo /usr/bin/install -D --mode="$mode" --no-target-directory "$source" "$target" \
            || fail "Cannot install $target."
    fi

    if [[ -n $activation ]]; then
        activate_unit
    fi
    if [[ -L $root.pending ]]; then
        if [[ $target == */tmpfiles.d/* ]]; then
            sudo systemd-tmpfiles --create "$target" || fail "Cannot apply $target."
        fi
        commit_file
    fi
}

activate_unit() {
    if [[ ! -L $root.pending && $activation == enable ]] \
        && systemctl is-enabled --quiet "$unit" && systemctl is-active --quiet "$unit"; then
        return 0
    fi

    sudo systemctl daemon-reload || fail 'Cannot reload systemd.'
    if [[ $activation == enable ]]; then
        sudo systemctl enable "$unit" || fail "Cannot enable $unit."
    fi
    if [[ $activation != manual ]]; then
        sudo systemctl restart "$unit" || fail "Cannot restart $unit."
    fi
}

clean() {
    check_system_file "$target" "$root" || exit 1
    [[ -L $root || -L $root.pending ]] || return 0

    if [[ -n $activation && -f $target ]]; then
        sudo systemctl stop "$unit" || fail "Cannot stop $unit."
        if [[ $activation == enable ]]; then
            sudo systemctl disable "$unit" || fail "Cannot disable $unit."
        fi
    fi

    on_remove || fail "Cannot clean up $target."
    sudo rm --force -- "$target" || fail "Cannot remove $target."
    if [[ -n $activation ]]; then
        sudo systemctl daemon-reload || fail 'Cannot reload systemd.'
    fi
    sudo rm --force -- "$root" "$root.pending" || fail "Cannot unpin $target."
}
