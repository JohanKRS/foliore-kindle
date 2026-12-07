#!/bin/sh
set -eu
lua=${LUAJIT:-luajit}
git ls-files -z '*.lua' | xargs -0 "$lua" tests/syntax.lua
for suite in queue booktools organize offline transfer settings release wrap eink stats reading wifi json battery shortcut dictionary progress typography; do
    "$lua" "tests/$suite.lua"
done
