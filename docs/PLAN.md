# Plan

What the app is, how it talks to the server, and the order of the work. The
mockups the design follows are in the project's files (`foliore-web/kindle-app/`).

## What it does

- **Library offline, whole.** On the first sign-in the Kindle downloads every book
  in the library: the current EPUB (the prepared copy, with the details and cover
  as edited in Foliore), never the imported originals. Later syncs fetch only what
  changed and remove what went to the Trash.
- **Foliore look.** Library grid that scrolls (header with the name, search, ✦ and
  Organize; bottom bar with Library, the book being read and the account), book
  page with a large cover, rating and "Read", reader with Foliore's bars and
  options, account box, statistics, settings. Popovers open under the button that
  opens them, as on the upright tablet; no bottom sheets.
- **Color where the screen has it.** On a Kindle Colorsoft the interface uses the
  web's colors (brass and moss); on other Kindles, black and gray.
- **Reading position both ways.** A place left on the Kindle opens in the web
  reader, and the other way round. Reading time counts in the statistics.
- **AI conversations**, only talking: about the library (✦ in the header) and
  about the book (✦ in the reader). No editing from the Kindle.
- **Dark, apart.** A dark interface and a dark reading, each its own switch in
  Settings: dark only in the library and the pages, only in the book, or both.
  Covers always keep their colours.
- **Where the reading is, if wanted.** The reader shows, or hides, a line with
  the chapter, the pages left in it, the page in the book and the percentage;
  what it shows is chosen in the reading options. The sleep screen can show how
  much of the book was read: the percentage in the titles' serif, with a thin
  bar (options shown before it is built).
- **It is the Kindle's interface while open.** No exit button; the power button
  sleeps and wakes into Foliore. The sleep screen shows the book's cover at full
  height, uncropped, with the sides in the cover's edge color. **Settings › Back
  to Kindle** returns to the Kindle's home without a restart.

## Pieces

### Server (foliore-web)

Most of what the app needs exists already (books, covers, reading, ratings,
stats, AI conversations). New:

1. **Device sign-in.** In Settings › Devices the web shows a 6-digit code that
   lasts a few minutes; the Kindle sends the server address and that code
   (`POST auth/device { code, name }`), or the username and password instead,
   and gets a device token (`fdev_…`). The password is never kept on the Kindle. Behind it is a session of a new kind (`device`) that
   carries the library key sealed with the token, like the MCP access, and lasts
   until revoked. The app sends it as `Authorization: Bearer fdev_…`; requests
   with it need no CSRF token (nothing is sent on their behalf by a browser).
2. **Devices in Settings.** The signed-in devices, with when they were last
   used, and a button to sign each one out.
3. **A book's file for a device.** `GET device/file?id=` makes sure the prepared
   EPUB is current and sends it, with its version as ETag, so an unchanged book
   answers 304.
4. **A manifest for syncing.** `GET device/library` lists each book with what the
   grid and the book page show (details, rating, reading state) and the versions
   of its cover and file, so the Kindle can tell what to fetch.

### Kindle app (this repository)

- `foliore.koplugin/`: the app as a KOReader plugin.
  - `api.lua` (HTTP with the device token), `sync.lua` (manifest, downloads,
    queue of positions and changes made offline), `store.lua` (local state).
  - `ui/`: theme (fonts, colors, Colorsoft detection), library, book page,
    popovers, account box, statistics, settings, conversations.
  - `ai.lua`: whether the account has an AI key, the conversations, and the
    requests that wait for the AI (in the background on the server).
  - `reader/`: in the reader, `locator.lua` (KOReader's pages ⇄ the web
    reader's locators, `href`, `progression`, `textOffset`, `quote`),
    `reading.lua` (the place and the reading time, sent and caught up), and
    the conversation about the book: `bookchat.lua`, with `booktools.lua`,
    which answers the AI's searches and readings in the book here, as the
    web's book tools do.
- `patches/`: KOReader user patches that open Foliore instead of the file
  browser, hide KOReader's menus in the reader, and draw the sleep screen.
- `launcher/`: how the Kindle starts it: a scriptlet (`Foliore.sh` in
  `documents/`) that shows in the Kindle's library as a book with its own
  cover (`# Name:`, `# Author:` and `# Icon:` lines, the cover written in as a
  data URI). No KUAL entry: on current firmware KUAL is obsolete, and
  scriptlets took its place.
- `tools/build.sh`: downloads the fixed KOReader release for the Kindle
  (`kindlehf`, firmware 5.16.3 and later), adds the plugin and patches, and
  writes the release zip, laid out as the Kindle's storage: `foliore/koreader/`
  (apart from any KOReader in `koreader/`, with its own settings) and
  `documents/Foliore.sh`. GitHub Actions publishes it when a new version
  reaches main.

## Order

1. Server: device sign-in, devices in Settings, device file, manifest (one PR in
   foliore-web, with tests).
2. App skeleton: sign-in screen, first sync of the whole library, library grid,
   book page, opening a book in the reader. Tested in KOReader's desktop build
   against a local server, with screenshots (see DEVELOPMENT.md).
3. Reader: Foliore bars and options, KOReader's menus hidden, position sync both
   ways, reading time.
4. Statistics, account box, settings, sleep screen, color.
5. Conversations about the library and the book.
6. Release zip, install guide, first install on the Kindle. The first run is
   part of the product: the launcher's cover (options shown before it is
   final), installing by copying one folder, the sign-in screen with the code,
   and the first sync showing the covers as they arrive.
