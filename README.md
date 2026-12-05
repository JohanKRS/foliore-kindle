# Foliore for Kindle

A reading app for jailbroken Kindles that keeps the Kindle in step with your own
[Foliore](https://github.com/JohanKRS/foliore-web) server: the whole library offline,
the covers and details as you edited them, your reading position going both ways with
the web reader, ratings, statistics and the AI conversations about your library and
your books.

It is built on [KOReader](https://github.com/koreader/koreader), which it bundles in a
fixed version, with the Foliore look on top: the library grid, the book page, the
reader, statistics and settings. While it is open it is the Kindle's interface; the
reader returns to Amazon on sleep if a PIN is enabled. **Back to Kindle** is
available before sign-in and in Settings.

> Status: in development. See [docs/PLAN.md](docs/PLAN.md).

## Requirements

- A jailbroken Kindle on firmware 5.16.3 or later that runs scriptlets (see
  [kindlemodding.org](https://kindlemodding.org/)).
- A Foliore server (Foliore Web 0.28 or later, with Settings › Devices).

## Installing

Use a published [release](https://github.com/JohanKRS/foliore-kindle/releases)
or, for a development version, the artifact from a successful CI run. Copy
`foliore/` and the single `Foliore.sh` scriptlet as described in the guide.
The [install guide](docs/INSTALL.md) has the steps, how to update and how to remove it.

## Use it at your own risk

Jailbreaking a Kindle and running software Amazon did not make is something you
choose to do on your own device, and it may void its warranty. This app is meant to
live only in the Kindle's user storage, as KOReader does, and to change none of the
Kindle's system files. Even so:

- **It comes with no warranty of any kind.** As the GPL-3.0 says (sections 15 and 16),
  it is provided "as is", and nobody who wrote or shares it is liable for any damage
  it causes: a Kindle that stops starting ("bricked"), lost books, notes, highlights
  or reading positions, a firmware update that no longer works, or anything else.
- Keep a backup of your Kindle's documents before you install it, and keep your
  books in Foliore, which is where this app copies them from.
- Amazon may change the Kindle's software at any time in ways that stop this app, or
  the jailbreak, from working.

If you are not comfortable with that, do not install it.

## Licenses

Foliore for Kindle is free software under the GNU General Public License, version 3
([LICENSE](LICENSE)), like the rest of Foliore. The release zip has a copy of it in
the plugin's folder.

The zip also carries other people's work, each under its own license:

- **[KOReader](https://github.com/koreader/koreader)**, in `foliore/koreader/`, under
  the GNU Affero General Public License, version 3. It is KOReader's own build for
  the Kindle, version v2026.07.2 as published at ota.koreader.rocks, unchanged;
  Foliore's plugin and patch are added beside it, in `plugins/` and `patches/`. Its
  source code for that version is at
  [github.com/koreader/koreader/tree/v2026.07.2](https://github.com/koreader/koreader/tree/v2026.07.2).
  Its license is in `foliore/koreader/COPYING`, and the libraries and fonts it ships
  (among them the Noto and Droid Sans Mono fonts Foliore uses) keep theirs in its
  folders.
- **[Cormorant Garamond](https://github.com/CatharsisFonts/Cormorant)**, by the
  Cormorant Project Authors, under the SIL Open Font License 1.1
  ([fonts/OFL.txt](foliore.koplugin/fonts/OFL.txt)).
- **[Noto Sans](https://github.com/notofonts/latin-greek-cyrillic)** Medium and
  SemiBold, for the heavier text weights, by the Noto Project Authors, under the
  SIL Open Font License 1.1 ([fonts/NotoSans-OFL.txt](foliore.koplugin/fonts/NotoSans-OFL.txt)).
- **[Material Icons](https://github.com/google/material-design-icons)**, by Google,
  under the Apache License 2.0 ([icons/NOTICE](foliore.koplugin/icons/NOTICE),
  [icons/LICENSE-2.0.txt](foliore.koplugin/icons/LICENSE-2.0.txt)).

The dictionaries are not in the zip: each Kindle takes them from its own Foliore
server, which downloads those its administrator adds. They are
**[Wiktionary](https://www.wiktionary.org/)**'s, by its contributors, under the
Creative Commons Attribution-ShareAlike 4.0 license
([CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)), built as StarDict
dictionaries by **[xxyzz/wiktionary_stardict](https://github.com/xxyzz/wiktionary_stardict)**
(GPL-3.0-or-later) and repacked unchanged on Foliore Web's `dictionaries` release.

The app shows these licenses in Settings › About › Licenses and acknowledgements.

Foliore is an independent project. It is not affiliated with, endorsed by or
sponsored by Amazon, nor by the KOReader project. Kindle is a trademark of
Amazon.com, Inc. or its affiliates.

## Acknowledgements

- [KOReader](https://koreader.rocks/) and everyone who builds it: the reader, the
  e-ink drawing and the Kindle support this app stands on.
- [KindleModding](https://github.com/KindleModding) and
  [kindlemodding.org](https://kindlemodding.org/): the jailbreaks (WinterBreak,
  AdBreak and the ones before them), the hotfix that lets the Kindle run scriptlets,
  and the guides that make installing any of this possible.
- The Kindle developers of the [MobileRead forums](https://www.mobileread.com/forums/),
  whose years of work on the Kindle's insides all of the above builds on.
- The Cormorant project, for the type of the titles, and Google, for Material Icons.
- Wiktionary's contributors, for the definitions, and
  [xxyzz](https://github.com/xxyzz/wiktionary_stardict), for building them into
  dictionaries KOReader reads.
