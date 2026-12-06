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
3. Sign in with the address of a Foliore and a code from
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
- `foliore/reader/`: in KOReader's reader (through `main.lua`, the plugin):
  `reading.lua` sends the place read and the time, and goes to a place read
  elsewhere; `locator.lua` names a place as the web's reader does;
  `dictionary.lua` is the window of a word held, over KOReader's own lookup.
- `foliore/battery.lua`: the battery's log (`battery.csv` in the library's
  folder, written only when the Kindle sleeps, charges or leaves, and every
  half hour awake) and what it tells: per day and week, what went to the
  sleep, the use, the light and the Wi-Fi, by what each costs
  (`Battery.COST`), and whether it is normal (`Battery.flags`). Its screen is
  `foliore/ui/battery.lua` (Settings › About › Battery).
- `foliore/dictionaries.lua`: the server's dictionaries, kept in KOReader's
  `data/dict/foliore/` and fetched after the account's details at each sync
  (only those whose version changed); KOReader looks words up in them, the
  book's language first.

## The place read, between the Kindle and the web

The web names a place by its chapter's path (`href`), how far into it
(`progression`), the offset in the chapter's text (`textOffset`, UTF-16 units
over the body's text nodes but script, style, nav and the like) and the next
100 units of text (`quote`). KOReader names it by an XPointer into its own
copy of the text, laid out with other spaces. `locator.lua` reads the
chapter's file the way a browser does, compares the two texts without their
spaces, and looks for a few words of the place nearest to where the count
says; a place from the web becomes the page that holds it.

## Words in each language

The app speaks the web's eight languages, in the web's own words.
`foliore/strings.lua` is made by `node tools/i18n/strings.mjs
[foliore-web/assets/i18n]` from the web's translations: `tools/i18n/strings.json`
names, for each of the app's keys, the web's key it takes (and how its
placeholders are named here), or gives the text in every language for the few
things only the Kindle says. Change those and run it again; never edit
`strings.lua`. `foliore/dates.lua` (months, days, numbers) is made the same way
by `tools/i18n/dates.mjs`, from the browser's own formats.

## The release

`tools/build.sh [version]` writes `dist/foliore-kindle-<version>.zip`: KOReader
for the Kindle (`kindlehf`) in the version the app is built on, downloaded once
from KOReader's own server and checked against its SHA-256, with the plugin in
`plugins/` and the patch in `patches/`, under `foliore/koreader/`; and
`documents/Foliore.sh`, made from `launcher/Foliore.sh` with `launcher/cover.png`
written into its `# Icon:` line. The Kindle reads a scriptlet's header from its
first six lines only.
Keep the cover light (300 × 400, 64 colours, `pngquant 64`): after each USB
connection the Kindle writes it out again, and the shortcut is back in the
library only then. A copy goes in the plugin as `shortcut.sh`, so the updates
bring it too (`foliore/shortcut.lua`, when Foliore starts).

The version is the one in `foliore/version.lua`. One with a suffix
(`0.1.0-dev`) is never released; when a version without one reaches main, the
Release workflow builds it and publishes it on GitHub with its CHANGELOG.md
section. Every pull request builds the zip too (CI › Release zip), and keeps it
for two weeks as the run's artifact.

## Tests

- `luajit tests/syntax.lua $(git ls-files '*.lua')`: every Lua file loads.
- `luajit tests/queue.lua` (KOReader's luajit or any LuaJIT, from the repository's root):
  how places and reading time wait to be sent offline.
- `luajit tests/booktools.lua`: what the AI sees of a book in the reader's
  conversation (searches, sections, the contents, the passages it points to),
  counted in UTF-16 units and folded as the web's book tools do, and never past
  where the reader is unless the whole book is open to it.
- `luajit tests/battery.lua`: the battery's log read back (what went to what,
  per day and week, the charge left out, a night that drained) and written
  (only when the Kindle sleeps, a new light only once it settles).
- `luajit tests/dictionary.lua`: the dictionary window's tabs and KOReader's
  own lookup start with the definitions in the book's language, then follow
  the reader's order.
- `luajit tests/wrap.lua`: lines broken at spaces and, in Chinese and Japanese,
  between characters, with no closing mark starting a line and no opening mark
  ending one.
- `tests/chapter-text/run.sh <luajit> [book.epub...]`: the chapter's text read
  by `locator.lua` is exactly the web reader's, for an edge case file and every
  chapter of the books given (Node and Playwright compare it with Chromium's).
- In the desktop build: open a book, turn pages, and the place shows in the
  web's reader (and back), against a local Foliore.
