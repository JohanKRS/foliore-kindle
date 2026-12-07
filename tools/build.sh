#!/bin/bash
# Builds the release zip: KOReader for the Kindle (kindlehf: firmware 5.16.3
# and later) in a fixed version, from KOReader's own server, with Foliore's
# plugin and patch, and the scriptlet that shows Foliore in the Kindle's library.
#
#   tools/build.sh [version]
#
# The version is the plugin's (foliore/version.lua) unless given. Writes
# dist/foliore-kindle-<version>.zip, the app alone for the Kindle's own updates
# (dist/foliore-kindle-<version>-app.tar.gz), their SHA-256 and the release
# notes (the version's section of CHANGELOG.md, dist/notes.md). The zip is
# laid out as the Kindle's own storage, so installing is copying its two
# folders over:
#
#   foliore/koreader/      KOReader, with plugins/foliore.koplugin (its LICENSE and a copy of the scriptlet in it) and patches/
#   documents/Foliore.sh   the scriptlet, its cover inside it
#
# Foliore's KOReader lives apart from any KOReader already on the Kindle
# (/mnt/us/koreader), with its own settings, and the books go next to it
# (/mnt/us/foliore/books), where the Kindle's library does not look.
set -euo pipefail

KOREADER_VERSION=v2026.07.2
KOREADER_SHA256=81007d614ab229554056cbea938a07c25449251f8e51e1f7471c786d05c77a33
KOREADER_URL="https://ota.koreader.rocks/koreader-kindlehf-${KOREADER_VERSION}.targz"

REPO=$(cd "$(dirname "$0")/.." && pwd)
cd "$REPO"
VERSION=${1:-$(sed -n 's/^return "\(.*\)"$/\1/p' foliore.koplugin/foliore/version.lua)}
VERSION=${VERSION#v}
[ -n "$VERSION" ] || { echo "no version" >&2; exit 1; }

# KOReader, downloaded once and checked.
mkdir -p .cache
TARGZ=.cache/koreader-kindlehf-${KOREADER_VERSION}.targz
if [ ! -f "$TARGZ" ] || ! echo "$KOREADER_SHA256  $TARGZ" | sha256sum -c --status; then
    echo "Downloading KOReader ${KOREADER_VERSION}"
    curl -fL --retry 4 -o "$TARGZ.part" "$KOREADER_URL"
    mv "$TARGZ.part" "$TARGZ"
fi
echo "$KOREADER_SHA256  $TARGZ" | sha256sum -c --quiet

STAGE=build/foliore-kindle
rm -rf "$STAGE"
mkdir -p "$STAGE/foliore" "$STAGE/documents"
tar -xzf "$TARGZ" -C "$STAGE/foliore" koreader
KO=$STAGE/foliore/koreader
[ "$(cat "$KO/git-rev")" = "$KOREADER_VERSION" ] || { echo "unexpected KOReader $(cat "$KO/git-rev")" >&2; exit 1; }

# Keep the native PIN and restore only the services this private launcher stopped.
patch --fuzz=0 -d "$KO" -p1 < tools/kindle-launcher.patch
sh -n "$KO/koreader.sh"
sh tools/launcher-test.sh "$KO/koreader.sh"

# Foliore: the plugin (its version written in) and the patch.
cp -R foliore.koplugin "$KO/plugins/foliore.koplugin"
cp LICENSE "$KO/plugins/foliore.koplugin/LICENSE"
printf -- '--- The version of Foliore for the Kindle (tools/build.sh writes it into the package).\nreturn "%s"\n' "$VERSION" \
    >"$KO/plugins/foliore.koplugin/foliore/version.lua"
mkdir -p "$KO/patches"
cp patches/*.lua "$KO/patches/"

# The scriptlet, its cover as a data URI (the Kindle keeps it as the book's thumbnail).
while IFS= read -r line; do
    if [ "$line" = "# Icon: @ICON@" ]; then
        printf '# Icon: data:image/png;base64,'
        base64 -w0 launcher/cover.png
        printf '\n'
    else
        printf '%s\n' "$line"
    fi
done <launcher/Foliore.sh >"$STAGE/documents/Foliore.sh"
head -c 4096 "$STAGE/documents/Foliore.sh" | head -n 6 | grep -q '^# Icon: data:image/png;base64,' || { echo "the scriptlet has no icon" >&2; exit 1; }
# The same in the plugin, for the updates to bring (foliore/shortcut.lua).
cp "$STAGE/documents/Foliore.sh" "$KO/plugins/foliore.koplugin/shortcut.sh"

mkdir -p dist
NAME=foliore-kindle-${VERSION}.zip
rm -f "dist/$NAME"
(cd "$STAGE" && zip -qr9X "$REPO/dist/$NAME" foliore documents)
(cd dist && sha256sum "$NAME" >"$NAME.sha256")

# The app alone, for the Kindle's own updates (foliore/updater.lua): the plugin,
# the patches and the KOReader version they go with, paths from KOReader's folder.
APP=foliore-kindle-${VERSION}-app.tar.gz
printf '%s\n' "$KOREADER_VERSION" >build/koreader.version
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 -cf - \
    -C "$KO" plugins/foliore.koplugin patches -C "$REPO/build" koreader.version | gzip -9n >"dist/$APP"
(cd dist && sha256sum "$APP" >"$APP.sha256")

# What a Kindle reads to update (foliore/release.lua, Release.manifest), from
# releases/latest/download/release.json: GitHub's API answers 60 times an hour
# per address without a sign-in, and a home's other devices share them.
entry() {
    printf '{"name":"%s","size":%s,"sha256":"%s"}' "$1" "$(wc -c <"dist/$1" | tr -d ' ')" "$(cut -d' ' -f1 "dist/$1.sha256")"
}
# With the notes of this version and of the ones before it (newest first, up
# to 30), the CHANGELOG.md sections, which the Kindle shows before updating; a
# test build (0.4.0-dev) has those of the released versions.
release_notes() {
    awk -v from="$VERSION" -v max=30 '
        BEGIN { if (from !~ /^[0-9]+\.[0-9]+\.[0-9]+$/) taking = 1 }
        function esc(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); gsub(/\t/, "\\t", s); gsub(/\r/, "", s); return s }
        function flush(   first, last, i, text) {
            if (version != "" && taking && count < max) {
                first = 1; while (first <= n && lines[first] ~ /^[ \t]*$/) first++
                last = n; while (last >= first && lines[last] ~ /^[ \t]*$/) last--
                text = ""
                for (i = first; i <= last; i++) text = text (i > first ? "\\n" : "") esc(lines[i])
                printf "%s{\"version\":\"%s\",\"text\":\"%s\"}", (count ? "," : ""), version, text
                count++
            }
            n = 0
        }
        /^## / {
            flush()
            version = ""
            if (match($0, /^## \[[0-9]+\.[0-9]+\.[0-9]+\]/)) {
                version = substr($0, 5, RLENGTH - 5)
                if (version == from) taking = 1
            }
            next
        }
        version != "" { lines[++n] = $0 }
        END { flush() }
    ' CHANGELOG.md
}
printf '{"version":"%s","app":%s,"package":%s,"notes":[%s]}\n' "$VERSION" "$(entry "$APP")" "$(entry "$NAME")" "$(release_notes)" >dist/release.json

# Release notes: the CHANGELOG section for this version. A version given must
# have one; a test build falls back to the Unreleased section.
notes() {
    awk -v version="$1" '
        index($0, "## [" version "]") == 1 { printing = 1; next }
        printing && /^## / { exit }
        printing { print }
    ' CHANGELOG.md
}
notes "$VERSION" >dist/notes.md
if [ ! -s dist/notes.md ]; then
    if [ $# -gt 0 ]; then
        echo "CHANGELOG.md has no section for $VERSION" >&2
        exit 1
    fi
    notes Unreleased >dist/notes.md
fi

echo "Built dist/$NAME"
