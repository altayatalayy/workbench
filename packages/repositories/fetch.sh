# shellcheck shell=bash
declare -A repositories
failed=0

# Usage: fetch PATH
fetch() (
    # Credential helpers can choose the account by directory.
    cd "$HOME/${1%/*}" || exit 1
    # systemd ends processes that outlive the service, so finish the maintenance here.
    git --git-dir="${1##*/}" -c maintenance.autoDetach=false \
        fetch --quiet --no-write-fetch-head origin
)

export PATH="${WORKBENCH:-$HOME/.local/state/workbench/profile}/bin:$PATH"
# Fail instead of asking for a password in the background.
export GIT_TERMINAL_PROMPT=0 GIT_ASKPASS='' SSH_ASKPASS_REQUIRE=never

for path in "${!repositories[@]}"; do
    if ! fetch "$path"; then
        echo "Cannot fetch $path." >&2
        failed=1
    fi
done
exit "$failed"
