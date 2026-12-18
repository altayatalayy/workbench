#!/bin/sh

case ${WORKBENCH_RECORDS##*/} in
    codex) name=codex target="$HOME/.codex/packages/standalone/current/bin/codex" ;;
    claude) name=claude target="$HOME/.local/share/claude/versions/1" ;;
    copilot) name=copilot target="$HOME/.local/bin/copilot" ;;
    *) exit 1 ;;
esac

echo "$name install" >>"${log:?}"
[ "$FAIL_INSTALLER" != "$name" ] || exit 1
mkdir -p "${target%/*}" || exit 1
cat >"$target" <<SCRIPT || exit 1
#!$(command -v sh)
echo "$name \$1" >>"\$log"
SCRIPT
chmod +x "$target" || exit 1
[ "$name" = copilot ] || ln -s -f "$target" "$HOME/.local/bin/$name"
