#!/bin/bash
# Runs Foliore in KOReader's desktop build (Linux AppImage, extracted), at the
# size of a Kindle Colorsoft (632 x 840 at half its pixels, or 1264 x 1680).
#
#   tools/dev/run.sh <koreader dir> [width height]
#
# <koreader dir> is the extracted AppImage's usr/lib/koreader. The plugin and
# the patches are linked into it and into a separate home, so that nothing of
# a KOReader of your own is touched. With tools/dev/2-zz-dev.lua (linked too),
# commands written to $KODEV_CMD drive it: "tap x y", "swipe north 300 x y",
# "shot file.png", "lua <code>", "quit".
set -e
KO=${1:?the extracted KOReader (usr/lib/koreader)}
W=${2:-632}
H=${3:-840}
REPO=$(cd "$(dirname "$0")/../.." && pwd)
DEV_HOME=${DEV_HOME:-$REPO/.dev-home}
DATA=$DEV_HOME/.config/koreader
mkdir -p "$DATA/patches"
ln -sfn "$REPO/foliore.koplugin" "$KO/plugins/foliore.koplugin"
ln -sfn "$REPO/patches/2-foliore.lua" "$DATA/patches/2-foliore.lua"
ln -sfn "$REPO/tools/dev/2-zz-dev.lua" "$DATA/patches/2-zz-dev.lua"
cd "$KO"
export KO_HOME="$DATA" HOME="$DEV_HOME" KO_MULTIUSER=1 EMULATE_READER_W=$W EMULATE_READER_H=$H
export KODEV_CMD=${KODEV_CMD:-/tmp/kodev.cmd}
if [ -z "$DISPLAY" ]; then
    exec xvfb-run -a -s "-screen 0 $((W + 40))x$((H + 40))x24" ./reader.lua
fi
exec ./reader.lua
