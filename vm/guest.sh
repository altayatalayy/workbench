#!/usr/bin/env bash
set -Eeo pipefail
# shellcheck source=vm/setup.sh
source /vm/setup.sh

case ${mode:?} in
    check) "$check" ;;
    shell)
        export PATH="$generation/bin:$PATH"
        echo 'Run check, apply or uninstall. Exit the shell to destroy the VM.'
        # The last command's status is not a test result.
        bash --norc -i || true
        ;;
    full)
        if [[ ! -f /rebooted ]]; then
            "$check"
            "$apply"
            "$apply"
            request_reboot
            exit 0
        fi
        "$check"
        if [[ -f $generation/test.sh ]]; then
            PATH="$profile/bin:$HOME/.local/bin:$PATH" bash -eo pipefail "$generation/test.sh"
        fi
        "$uninstall"
        [[ ! -e $state ]]
        ;;
    *) exit 1 ;;
esac
