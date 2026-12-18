# shellcheck shell=bash
: "${XDG_CACHE_HOME:?}" "${XDG_DATA_HOME:?}" "${XDG_STATE_HOME:?}" "${WORKBENCH_RECORDS:?}"

setup_cli() {
    name=$1
    bin="$HOME/.local/bin"

    # Vendor installers edit shell startup files when their target is missing from PATH.
    export PATH="$PATH:$bin"
}

install_cli() {
    local interpreter=$1 url=$2 existing installer

    mkdir --parents "$bin" || fail "Cannot create $bin."
    local command="$bin/$name" record="$WORKBENCH_RECORDS/managed"

    if [[ -e $record ]]; then
        [[ ! -x $command ]] || return 0
    elif existing=$(command -v "$name") || [[ -e $command || -L $command ]]; then
        echo "Keeping the existing $name at ${existing:-$command}."
        return 0
    fi

    installer=$(curl --fail --silent --show-error --location "$url") \
        || fail "Cannot download the $name installer from $url."

    # Record ownership first so that clean() covers an interrupted installer.
    touch "$record" || fail "Cannot write $record."
    "$interpreter" <<<"$installer" || fail "The $name installer failed."
    [[ -x $command ]] || fail "The $name installer did not create $command."
}

# Remove the command only while it still belongs to the vendor installation.
remove_cli() {
    local installation=$1 command="$bin/$name" target
    shift

    [[ -e $WORKBENCH_RECORDS/managed ]] || return 0

    target=$(readlink "$command") || target=$command
    if [[ $target == "$installation"* ]]; then
        rm --force -- "$command" || fail "Cannot remove $command."
    fi
    rm --recursive --force -- "$@" || fail "Cannot remove the $name installation."
}

update() {
    if [[ -e $WORKBENCH_RECORDS/managed && -x $bin/$name ]]; then
        "$bin/$name" update || fail "Cannot update $name."
    else
        install
    fi
}
