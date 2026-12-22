#!/bin/sh

target="$HOME/.local/bin/${COMMAND:?}"

echo "$COMMAND install" >>"${log:?}"
[ "$FAIL_INSTALLER" != "$COMMAND" ] || exit 1
echo "#!$(command -v sh)" >"$target" && chmod +x "$target"
