#!/bin/bash
# Checks that foliore/reader/locator.lua reads a chapter's text exactly as the web's
# reader counts it (the offsets of places read are in that text), for edge.xhtml and
# for every XHTML file of the EPUBs given:
#
#   tests/chapter-text/run.sh <luajit> [book.epub...]
#
# Needs Node with Playwright (its Chromium). <luajit> is KOReader's (in usr/lib/koreader).
set -e
LUAJIT=${1:?KOReader\'s luajit}
shift
HERE=$(cd "$(dirname "$0")" && pwd)
PLUGIN=$(cd "$HERE/../../foliore.koplugin" && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cp "$HERE/edge.xhtml" "$WORK/"
for epub in "$@"; do
    epub=$(realpath "$epub")
    dir="$WORK/$(basename "$epub" .epub)"
    mkdir -p "$dir"
    (cd "$dir" && unzip -qo "$epub")
done
files=()
while IFS= read -r file; do
    "$LUAJIT" "$HERE/lua-text.lua" "$PLUGIN" "$file" "$file.lua.txt"
    files+=("$file")
done < <(find "$WORK" -name '*.xhtml' -o -name '*.html' -o -name '*.htm')
node "$HERE/browser-text.cjs" "${files[@]}"
python3 "$HERE/compare.py" "$WORK"
