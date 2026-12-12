# Changelog

All notable changes to Foliore for Kindle are listed here. Versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.4.0] - 2026-12-12

With Foliore Web 1.5.0.

### Changed

- **Tт's choices are joined blocks**, as the web's: each section's choices in one thin box, the chosen ones filled in brass, no lines between the sections, the text's size (A 18 A) at the right of its name, and the switches closer together.
- **Settings look the same way**: each section's name in Cormorant, no lines between the rows, and the sync's hours, the sleep screen, the app's theme and the text's size and weight in joined blocks.

## [1.3.1] - 2026-12-07

With Foliore Web 1.1.0.

### Changed

- **Statistics list the most complete series first**: the largest share of their books read, then the most books read, then a series being read, as on the web.

## [1.3.0] - 2026-12-07

### Added

- **The light, in the reader.** A sun beside Tт, in the bar on top of the book, opens a small window with the light's slider and, on a Kindle that has it, the warm light's, the same as in the account's window, without leaving the book. A tap anywhere else closes it.

### Changed

- **A long title in the reader's bar ends after a whole word**, then "…", never in the middle of one.

## [1.2.0] - 2026-12-07

### Changed

- **The book's page in two columns.** The cover sits on the left, always as wide and as tall as its own proportions; beside it, the title, the author, the series with the book's number in it, the stars and Read. The About and the metadata follow below, the whole width, as before, so most of the About is on the first screen. With a larger text, the title grows a little less than the rest, to keep to its column.

## [1.1.0] - 2026-12-07

### Added

- **What a new version brings, before updating.** A tap on Update, in the library or in Settings › About, opens a small window with the title of each change of the version downloaded, grouped as here, and of any version the Kindle skipped, each under its number; Update in it restarts on the new version, Not now closes it. The notes come in the release's release.json, from this changelog, so the Kindle still never asks GitHub's API; they stay in English. A Kindle shows them from the update after the one that brings this, which still installs at once.

## [1.0.0] - 2026-12-07

Foliore for Kindle 1.0, with Foliore Web 1.0: your Foliore library on a jailbroken Kindle, in Foliore's own look, read offline and in step with the web. A Kindle on any 0.x version updates to it by itself, as before. Foliore Web 0.36.0 or later is enough for everything here, and 1.0.0 brings the same reading options to its reader.

### Foliore for Kindle at 1.0

- **The whole library, offline**, with the covers and details as edited in Foliore. Each sync brings only what changed, also with the Wi-Fi off most of the day: Automatic turns it on, syncs and turns it off again, every 6, 12 or 24 hours if you like.
- **Reading as on the web.** Foliore's typography and the same reading options as the web's in Tт, the line under the page with the chapter, the page among the whole book's pages and the percent, the contents, bookmarks and search.
- **The place read, both ways.** Carry on from the Kindle on the phone or the web, and back; when another device is behind, the Kindle asks before going back. Stars, Read and Abandoned and the reading time follow too, for the statistics.
- **The library and the book's page as in Foliore**, with Organize, series in stacks and the cover of the book being read on the sleep screen.
- **Dictionaries from your server**, offline, in a window by the word, the book's language first.
- **Conversations with the AI** about the book and the library, with the account's key.
- **A battery screen and log**, to see where the battery goes.
- **Updates by itself** from this repository's releases, checked against their SHA-256 and undone by itself if a version does not start.

### Added

- **Links as plain text, in Tт.** A switch under Justify text shows links like the words around them, without KOReader's navy or the book's own colour, underline, border, bold or italics, in any book and without cleaning its EPUB on the web first. A note's number stays raised, and a tap on a link still follows it. Off unless turned on, kept on the Kindle like the other reading options.
- **Use the book's formatting and Restore defaults, in Tт, as on the web.** The switch leaves the type, the line spacing, the alignment and the colours to the book; the size and the margins stay yours, and the rows the book decides go faint. Restore defaults sets every reading option back to Foliore's.

### Changed

- **Tт's choices have the same space between every two**, from the edge of their section's name, as on the web; its rows are a little lower, so that the new lines fit above the bottom bar.

### Fixed

- **With Progress set to Book, the page is the book's.** The line under the page and the reader's bar said the page within the part of the book being read ("Page 9 of 26"), next to the whole book's percent. They now say the page among all the book's pages ("Page 31 of 612 · 4%"), as the Kindle lays it out with the type chosen; with Progress set to Chapter, the chapter's pages, as before.

## [0.3.9] - 2026-12-06

### Added

- **A book whose EPUB was replaced or cleaned on the web opens in its new text, where you were.** Foliore Web 0.36.0 can take another edition of a book (Replace EPUB) or clean its file (Clean EPUB), and finds your place again in the new text. The Kindle already downloaded the new file at its next sync; it now also drops KOReader's notes of the old text, so the book opens at that place instead of a page of the old layout. A place read in the old text, waiting to be sent, goes (its time stays), and each place sent names its text, so the server keeps none of a text the book no longer has. Needs Foliore Web 0.36.0.

## [0.3.8] - 2026-12-06

### Changed

- **The dictionary opens on the book's own language.** A word of an English book now shows its English definition first, then the translation in your language; before, the tab in your language came first.

### Fixed

- **The percent read counts the book's text, not its parts.** Every part of an EPUB (the cover, the copyright page, the dedication, the contents, each chapter) counted the same, so a book with many short pages before its first chapter showed far too much read: a book of 38 parts, seven of them before the prologue, was at 24% a few pages into its second chapter, where it really is at 4%. Each part now weighs as much as its file in the EPUB, as Foliore Web 0.35.2 counts it, so the Kindle and the web show the same percent. A book being read shows its new percent once a page is turned.
- **The reader's bar says the progress Tт chooses.** With Progress set to Chapter, the line under the page said the chapter's progress but the bar at the foot, when open, still said the book's. It now says the same as the line ("Page 3 of 20 · 15% of the chapter"), and changes with it at once.

## [0.3.7] - 2026-12-06

### Fixed

- **The light shortcut now really takes the place of the old one.** In 0.3.6 the Kindle refused to move the new shortcut from Foliore's folder into documents/, so the old one, with its heavy cover, stayed. It is now written next to the old one and, where the Kindle refuses even that, written over it, checked by reading it back; what failed, if anything, goes to the log.

## [0.3.6] - 2026-12-06

### Changed

- **The shortcut in the Kindle's library is much lighter, and comes with the updates.** Its cover, kept inside documents/Foliore.sh, is now 300 × 400 with 64 colours: the shortcut goes from 465 KB to 51 KB. After the Kindle has been on a computer's USB it lists its documents again and writes each one's cover, and Foliore was back in the library only after two minutes or more. The app now carries the shortcut too and, when Foliore starts, puts it in place of an older one of Foliore's; the Kindle shows the new cover once its library comes back. It is never written again when it is the same, and none is made where there is none.

### Fixed

- **No "Something went wrong" on opening Foliore after an update.** When what waited to be sent (the place read, the reading time) could not go because the Wi-Fi was off, the sync ended as an error; it is now out of reach, which a sync in the background does not mention. A sync that finds another send under way waits for it instead of failing. What could not be sent, and why, is written to the log.

## [0.3.5] - 2026-12-06

### Added

- **Battery, in Settings › About.** The level, how many days it lasts at the last days' pace and the time in use today; whether the drain is normal; and the use of each of the last days (or weeks) in bars, each split between the sleep, the use, the light and the Wi-Fi. A bar touched shows what went to each, with the time each took and the light's level. Normal is what a Kindle Colorsoft uses (Amazon's eight weeks with half an hour a day, the light at 13 and the Wi-Fi off); a night asleep or a day in use that drained more is marked.
- **A battery log, read over USB.** Foliore notes in foliore/battery.csv each time the Kindle sleeps, really suspends, wakes (by a person or by its alarm) and charges, each change of light and Wi-Fi, and, while awake, a line every half hour, with the level, the light, the Wi-Fi and, where the Kindle tells them, the battery's voltage, current and temperature. The lines wait in memory and are written when the Kindle goes to sleep or charges: nothing wakes the Kindle for it.

## [0.3.4] - 2026-12-06

### Fixed

- **The place read on the Kindle now reaches Foliore.** The Kindle sends the time of each place read in milliseconds, and its 32-bit system wrote that number as a decimal ("1796588296000.0"), which the server refused: since the first version, the place, the progress and the reading time the Kindle sent never arrived, so the web and the phone never knew where the Kindle had stopped. Whole numbers now go as such.
- **Checking for updates no longer depends on GitHub's API**, which answers only 60 times an hour for each internet connection without a sign-in, shared by every device at home: past that, the check said "Offline". Each release now carries a small release.json, read from the latest release's downloads, which have no such limit; GitHub's API stays only for a release made before it. What made a check fail is now written to the log.
- **The log says where a sync of its own stops**, each step once, for a sync that does not end before the Wi-Fi goes off again.

## [0.3.3] - 2026-12-06

### Fixed

- **Automatic on the Kindle Colorsoft.** Foliore asked KOReader whether the Wi-Fi was on and connected, and KOReader looks at the network interface, which on the Colorsoft can stay there, with an address, while the Wi-Fi is off: Foliore took the Wi-Fi as connected, did not turn it on, and a check for updates or a sync said "Offline" at once (and the sync when the Kindle goes to sleep did not happen). It now asks the Kindle's own Wi-Fi service first, and writes what each side said in the log, for anything still amiss.

## [0.3.2] - 2026-12-06

### Changed

- **A book's page says how it will be read, as on the web.** The book in the middle of the bottom bar no longer says Read: it says Start reading for a book not opened yet, Continue reading for one being read (also one read again since it was read, now with how far it went under its cover) and Read again for one already read.
- **Read again starts at the first page.** A book read to its end, opened from its page (the bottom bar or its cover), opened at its last page; it now opens at its start, and the place it was left at its end is not gone to when the Kindle wakes. From the first page turned, the book shows Continue reading.

## [0.3.1] - 2026-12-06

### Changed

- **The year of publication leaves out the decades without books**, as on the web. One book much older than the rest pressed the others into a few rows at the end of a long, empty chart. Statistics now show a row for each year with books, in their decades, each decade named beside its middle row and marked off from the next by a notch; where decades without any book were left out, two strokes cut the line.

## [0.3.0] - 2026-12-06

### Added

- **A book's details on its page**, after the About, as the web shows them until Edit: title, subtitle, authors, author for sorting, series and number in it, language, publisher, date of publication, tags and ISBN, each with its icon and name, and a dash where there is nothing.

## [0.2.3] - 2026-12-06

### Fixed

- **Waiting for the Wi-Fi in Automatic.** The Kindle says its Wi-Fi is connected as soon as it has an address, a few seconds before the internet can be reached, so a sync or a check for updates that turned the Wi-Fi on said "Offline" at once. Foliore now waits until the network answers, up to 45 seconds, and so does the sync whenever the Wi-Fi connects.

## [0.2.2] - 2026-12-06

### Changed

- **Searching on Enter.** The library's search and the search in a book run when Enter is tapped on the keyboard (in the library, a tap outside the field too), not at each letter typed, so the screen no longer refreshes while typing.

### Removed

- **Pulling the library down to sync**, too easy to do by accident. Sync now, in the account's window, does it.

## [0.2.1] - 2026-12-06

### Changed

- **The library shows every sync**: a short line under the header while it runs, which runs to the end for a moment when the sync went through. The line, as when books and covers arrive, parts at the diamond in the middle of the header, follows both its sides and meets again past it.

### Fixed

- **Updates with the Wi-Fi on Automatic.** Tapping the version in Settings › About, or Try again, turns the Wi-Fi on for the check and off once it is over, instead of saying there is no connection. After a sync with the Wi-Fi turned on by Foliore, the Wi-Fi now stays on until the day's check for updates and its download are over (ten minutes at most), so a new version arrives on its own in Automatic too.
- **Sync now with the Wi-Fi on Automatic shows it is working**: the line under the header while the Wi-Fi connects and the sync runs, and "Offline" when no network is in reach, as with the Wi-Fi on.

## [0.2.0] - 2026-12-06

### Added

- **Wi-Fi off, automatic or on**, in one line of the account's window. Automatic is for reading with the Wi-Fi off: it turns the Wi-Fi on by itself, syncs and turns it off again, when the Kindle goes to sleep with reading not yet sent and as often as Settings › Sync every says. Wi-Fi turned on in Foliore stays on: Automatic turns off only what it turned on itself.
- **Sync every 6, 12 or 24 hours, or Off**, in Settings › Library on the Kindle. The Kindle wakes from sleep for it, syncs and sleeps again, with the sleep screen as it was; one missed while it slept (when the Kindle hibernates, for one) goes as soon as it wakes, and with no network in reach the next try waits an hour. With the Wi-Fi off, nothing wakes it.
- **A sync whenever the Wi-Fi connects**, on any screen, not only in the reader.

### Changed

- **The reader asks before going back to a place read elsewhere.** When the newer place from the phone, the web or another Kindle is behind the page open here (read further on the Kindle with its Wi-Fi off), the book no longer jumps back to it: a note at the foot says "On your phone you stopped at 42%", with Stay at 58% and Go to 42%, and stays until one is chosen. A place further on still moves the book, as before. Foliore Web 0.32.0 and later name the kind of device; earlier versions show "On another device".

## [0.1.1] - 2026-12-06

### Changed

- **The About text on a book's page** is in Noto Serif, easier to read in long paragraphs than the titles' Cormorant, in the weight chosen in Settings › Text.
- **The figures at the top of the statistics** are centred in their blocks, the blocks across the page.
- **Statistics scroll a section at a time**: each scroll down stops at the top of the next section, and scrolling up goes back to where it was.
- **Series stacks** as on the web: the books behind lean out at the sides as well as above.
- **The bottom bar's labels** are all in the same weight; the current one is marked by its colour.
- **Settings › Text** marks the chosen size and weight with a line under it.

### Fixed

- **The Kindle Colorsoft's screen refreshes**, with the colour screen's own waveforms as later KOReader versions use them: the scrollbar, choices and menus no longer flash, covers are no longer dithered twice, and a screen of covers that flashes clears in colour. Scrolling stays without a flash, with one every few scrolls, and a choice in Settings refreshes only itself.
- **Less ghosting on covers in the library**: after a scroll, the places where covers were and where they are now get a stronger colour refresh, and the rest of the screen the light one, all at once and each place once, as the Kindle's own library does.

## [0.1.0] - 2026-12-06

The first version: Foliore on a jailbroken Kindle (firmware 5.16.3 and later), built on KOReader v2026.07.2, which it brings along in its own folder, apart from any KOReader already on the Kindle. See the [install guide](https://github.com/JohanKRS/foliore-kindle/blob/main/docs/INSTALL.md).

- **Foliore in the Kindle's library.** Foliore shows among the Kindle's books with its own cover, and a tap opens it. While it is open it is the Kindle's interface: the power button puts it to sleep and wakes it (with a passcode set on the Kindle, sleep closes Foliore so that the Kindle asks for it as usual), and Back to the Kindle, on the sign-in screen and in Settings, returns to the Kindle's home without a restart.
- **Signing in with a code.** The server's HTTPS address and the six-digit code from Foliore's Settings › Devices, or the user name and password typed once. The Kindle keeps only a token of its own. Signing in to another account asks before erasing the previous one's library.
- **The whole library, offline.** The first sync brings every book, with its details and cover as edited in Foliore, the covers showing as they arrive. Later syncs bring only what changed, and books sent to the Trash leave the Kindle. A book replaces the copy there was only once it has arrived whole, and with little space left the downloads wait. Disconnecting the Kindle in Foliore's Settings › Devices erases its library; any other refused sign-in only locks it until the same account signs in again, with nothing lost.
- **The library and the book's page as in Foliore.** The grid with search and Organize (what is being read, read or abandoned, with a series or without, the series in stacks, the web's orders, the covers' size and what shows under them), a series' own screen, the book's page with its large cover, the rating, Read and Abandoned, and the account's window with sync, Wi-Fi and the front light.
- **Reading as in Foliore.** Foliore's typography, bars and reading options (font, size, spacing, margins, justified text, light or dark), with no hyphenation; the contents, the bookmarks and searching the book; a thin line with where the reading is, in the book or in the chapter, as chosen.
- **The place read, both ways.** A book left on the Kindle opens at the same place in the web's reader, and the other way round, and the reading time counts in the statistics, also when read offline.
- **Statistics and settings.** The web's statistics, kept for when there is no network; the sleep screen with the cover of the book being read (and how much was read, if chosen); a light or dark interface, apart from the reading's.
- **Conversations with the AI**, when the account has a key: about the library (✦ in the header) and about the book (✦ in the reader, or Ask the AI on a passage selected), only up to where the book was read unless the whole book is opened to it. The Kindle only talks: what the AI proposes to change is left to apply on the web.
- **Dictionaries, from the server.** The dictionaries added in Foliore's Settings › Dictionaries (Wiktionary's, in every language it has) come with each sync and stay on the Kindle, so they work offline; only those that changed are downloaded again. A touch held on a word opens a window by it in Foliore's look, with one tab per language of the definitions, the words linked in them opening in place (with a way back), and ✦ to ask the AI about the word. The book's language comes first; a word with no definition, or a book in a language with no dictionary, says so in the window.
- **Updates by itself**, from this repository's releases on GitHub: once a day, after a sync, the newer version is downloaded in the background and checked against its SHA-256; the library says it is ready, Update restarts on it in a few seconds (or it is used the next time Foliore opens), and a version that does not start is undone by itself. Settings › About shows the version, and a tap on it checks at once.
- **Licenses and acknowledgements** in Settings › About.
- **In the Kindle's language**, in the web's eight: English, Portuguese (Brazil), Spanish, French, German, Italian, Japanese and Chinese (Simplified).
- **Colour on a Kindle Colorsoft**, in the web's colours; black and grey on other Kindles.
