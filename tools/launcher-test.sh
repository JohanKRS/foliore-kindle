#!/bin/sh
# Tries the update steps of the patched koreader.sh (tools/kindle-launcher.patch)
# on a pretend KOReader folder: a new version takes the place of the old one, a
# version that tells it started stays, and one that did not is undone.
#
#   tools/launcher-test.sh path/to/koreader.sh
set -eu
SCRIPT=$1
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# Only the update functions, run in the pretend folder.
sed -n '/^FOLIORE_OTA=/,/^# NOTE: Keep doing an initial update check/p' "$SCRIPT" | sed '$d' >"$WORK/functions.sh"
grep -q '^foliore_update_check()' "$WORK/functions.sh"
grep -q '^foliore_restore()' "$WORK/functions.sh"
grep -q '^foliore_package_check()' "$WORK/functions.sh"

version() {
    mkdir -p "$1/plugins/foliore.koplugin/foliore" "$1/patches"
    printf -- '--- The version\nreturn "%s"\n' "$2" >"$1/plugins/foliore.koplugin/foliore/version.lua"
    echo "-- $2" >"$1/plugins/foliore.koplugin/main.lua"
    echo "-- $2" >"$1/patches/2-foliore.lua"
}
installed() {
    sed -n 's/^return "\(.*\)"$/\1/p' "$KOREADER_DIR/plugins/foliore.koplugin/foliore/version.lua"
}
# A version downloaded on the one installed now (or on the one given).
staged() {
    version "$KOREADER_DIR/ota/foliore-next" "$1"
    printf '%s\n%s\n' "$1" "${2:-$(installed)}" >"$KOREADER_DIR/ota/foliore-next/ready"
}
fail() { echo "launcher test: $*" >&2; exit 1; }

export KOREADER_DIR="$WORK/koreader"
mkdir -p "$KOREADER_DIR/ota" "$KOREADER_DIR/plugins/other.koplugin"
version "$KOREADER_DIR" 0.1.0
cd "$KOREADER_DIR"
logmsg() { :; }
sync() { :; }
. "$WORK/functions.sh"

# Nothing waiting: nothing changes.
foliore_update_check
[ "$(installed)" = 0.1.0 ] || fail "changed without an update"
[ ! -e ota/foliore-trial ] || fail "a trial without an update"

# A new version that starts and tells so stays.
staged 0.2.0
foliore_update_check
[ "$(installed)" = 0.2.0 ] || fail "the new version is not in place"
[ "$(cat patches/2-foliore.lua)" = "-- 0.2.0" ] || fail "the patches did not change"
[ -d plugins/other.koplugin ] || fail "another plugin was touched"
[ ! -e ota/foliore-next ] || fail "the update was left behind"
[ "$(cat ota/foliore-trial)" = 1 ] || fail "the trial did not count the start"
[ "$(sed -n 's/^return "\(.*\)"$/\1/p' ota/foliore-previous/plugins/foliore.koplugin/foliore/version.lua)" = 0.1.0 ] \
    || fail "the previous version was not kept"
rm ota/foliore-trial # what the app does once it shows
foliore_update_check
[ "$(installed)" = 0.2.0 ] || fail "a started version was undone"

# A new version that ends before it tells it started is undone.
staged 0.3.0
foliore_update_check
[ "$(installed)" = 0.3.0 ] || fail "0.3.0 is not in place"
[ -f ota/foliore-trial ] && foliore_restore
[ "$(installed)" = 0.2.0 ] || fail "the failed version was not undone"
[ "$(cat ota/foliore-restored)" = 0.3.0 ] || fail "the undone version was not told"
[ "$(cat patches/2-foliore.lua)" = "-- 0.2.0" ] || fail "the patches were not restored"
[ ! -e ota/foliore-trial ] && [ ! -e ota/foliore-previous ] || fail "the trial was left behind"
rm ota/foliore-restored

# A new version the Kindle was turned off on, before it told it started, is undone at the next start.
staged 0.4.0
foliore_update_check
foliore_update_check
[ "$(installed)" = 0.2.0 ] || fail "a second start without a word did not undo 0.4.0"
[ "$(cat ota/foliore-restored)" = 0.4.0 ] || fail "0.4.0 was not told"

# An update downloaded on another version (one put in by hand since) is dropped.
staged 0.6.0 0.1.0
foliore_update_check
[ "$(installed)" = 0.2.0 ] || fail "an update for another version was used"
[ ! -e ota/foliore-next ] || fail "an update for another version was kept"

# So is a whole package downloaded on another version; KOReader's own update is left alone.
: >ota/koreader.updated.tar
printf '0.6.0\n0.1.0\n' >ota/foliore-package.version
foliore_package_check
[ ! -e ota/koreader.updated.tar ] && [ ! -e ota/foliore-package.version ] || fail "a package for another version was kept"
: >ota/koreader.updated.tar
printf '0.6.0\n0.2.0\n' >ota/foliore-package.version
foliore_package_check
[ -e ota/koreader.updated.tar ] || fail "the package for this version was dropped"
rm ota/foliore-package.version
foliore_package_check
[ -e ota/koreader.updated.tar ] || fail "KOReader's own update was dropped"
rm ota/koreader.updated.tar

# An update that is still being written is left alone.
version ota/foliore-next 0.5.0
foliore_update_check
[ "$(installed)" = 0.2.0 ] || fail "an unfinished update was used"

echo "Launcher updates passed."
