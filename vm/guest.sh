#!/usr/bin/env bash
set -Eeo pipefail
# shellcheck source=vm/setup.sh
source /vm/setup.sh

start_keyring
if [[ ! -f /rebooted ]]; then
    "$generation/bin/fill-keyring"
fi

if [[ ${mode:?} == vm ]]; then
    export PATH="$generation/bin:$PATH"
    echo 'Run check, apply, healthcheck or uninstall. Exit the shell to destroy the VM.'
    # The last command's status is not a test result.
    bash --norc -i || true
elif [[ ! -f /rebooted ]]; then
    "$apply"
    # A second run must succeed without anything left to do.
    "$apply"
    request_reboot
else
    "$healthcheck"
    "$uninstall"
    [[ ! -e $state ]]
fi
