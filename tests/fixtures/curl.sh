#!/bin/bash

while (($#)) && [[ $1 != --output ]]; do
    shift
done
installer=${2:?Missing installer path}
name=${installer##*/}

printf 'install tests/fixtures/vendor.sh "%s"\n' "$HOME/.local/bin/$name" >"$installer"
