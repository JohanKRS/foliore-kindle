# Development

Foliore for Kindle is a KOReader plugin (`foliore.koplugin/`) and a user patch
(`patches/2-foliore.lua`) that opens Foliore's screens instead of KOReader's
file browser. It runs the same in KOReader's desktop build, which is how it is
built and tested.

## Running it on a computer

1. Get the KOReader release the app is built on (`v2026.07.2`), the Linux
   AppImage, and extract it: `./koreader-v2026.07.2-x86_64.AppImage --appimage-extract`.
2. Run `tools/dev/run.sh squashfs-root/usr/lib/koreader` (or with `1264 1680`
   for a Colorsoft's full size). It links the plugin and the patches into that
   KOReader and keeps its settings in `.dev-home/`, apart from any KOReader of
   your own.
3. Sign in with the address of a Foliore (0.27 or later) and a code from
   Settings › Devices. A local Foliore (`php -S 127.0.0.1:8123 tools/dev-router.php`
   in foliore-web) is reached as `http://127.0.0.1:8123/`.

Without a display it runs under `xvfb-run`. `tools/dev/2-zz-dev.lua` then
drives it from a file (`$KODEV_CMD`, `/tmp/kodev.cmd` by default), one command
a line:

```
tap 316 500
swipe north 300 316 600
lua require('foliore/app').signin:typed('code', '123456')
shot /tmp/library.png
quit
```

## Where things are

- `foliore/app.lua`: the screens and how one leads to the other.
- `foliore/api.lua`, `sync.lua`, `store.lua`: the server, the sync, what the
  device keeps (`/mnt/us/foliore` on a Kindle, KOReader's data folder elsewhere).
- `foliore/theme.lua`: sizes in the mockups' units (a screen 632 wide), the
  palettes (colour or grey, light or dark), type, drawing helpers.
- `foliore/ui/`: the screens, each painted whole by itself (`base.lua`), and
  the parts they share (`chrome.lua`, `covers.lua`, `popover.lua`, `search.lua`).
