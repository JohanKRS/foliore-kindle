# Foliore for Kindle

A reading app for jailbroken Kindles that keeps the Kindle in step with your own
[Foliore](https://github.com/JohanKRS/foliore-web) server: the whole library offline,
the covers and details as you edited them, your reading position going both ways with
the web reader, ratings, statistics and the AI conversations about your library and
your books.

It is built on [KOReader](https://github.com/koreader/koreader), which it bundles in a
fixed version, with the Foliore look on top: the library grid, the book page, the
reader, statistics and settings. While it is open it is the Kindle's interface; the
power button only puts it to sleep, and **Settings › Back to Kindle** returns to the
Kindle's own home without a restart.

> Status: in development. See [docs/PLAN.md](docs/PLAN.md).

## Requirements

- A jailbroken Kindle on firmware 5.16.3 or later that runs scriptlets (see
  [kindlemodding.org](https://kindlemodding.org/)).
- A Foliore server (Foliore Web 0.28 or later, with Settings › Devices).

## Installing

Download the zip from the [Releases](https://github.com/JohanKRS/foliore-kindle/releases),
copy its two folders to the Kindle over USB, and tap Foliore in the Kindle's library.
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

## License

GPL-3.0, like the rest of Foliore. KOReader, which the release bundles, is AGPL-3.0.

Foliore is an independent project. It is not affiliated with, endorsed by or
sponsored by Amazon. Kindle is a trademark of Amazon.com, Inc. or its affiliates.
