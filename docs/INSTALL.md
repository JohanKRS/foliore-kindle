# Installing Foliore on a Kindle

Read [Use it at your own risk](../README.md#use-it-at-your-own-risk) first.

## What you need

- **A jailbroken Kindle on firmware 5.16.3 or later** that runs scriptlets: `.sh`
  files in `documents/` that show in the Kindle's library as books and run when
  tapped. A jailbreak made with [kindlemodding.org](https://kindlemodding.org/)'s
  guide, with its hotfix, has them. If KOReader installed with KPM
  (`;kpm install koreader`) shows in your library as a book, you have them too.
- **Foliore Web 0.28 or later**, with Settings › Devices.
- A computer and the Kindle's USB cable. On a Mac, newer Kindles need an MTP app
  such as [OpenMTP](https://openmtp.ganeshrvel.com/) to show their files.

Foliore brings its own KOReader, in its own folder. A KOReader you already have
(`koreader/`) is not touched, and both can stay on the Kindle.

## Installing

1. Download `foliore-kindle-<version>.zip` from the
   [Releases](https://github.com/JohanKRS/foliore-kindle/releases) and unzip it.
   It holds two folders, `foliore` and `documents`.
2. Connect the Kindle to the computer and open its storage: the folder that
   already has `documents`.
3. Copy both folders there. `documents` merges with the Kindle's own, adding
   only `Foliore.sh`.
4. Eject the Kindle. After a moment Foliore shows in its library, with its cover.
5. Tap it. With Wi-Fi on, type your Foliore's address and the code from
   Settings › Devices › Connect a device on the web (or your user name and
   password, once).
6. The first sync brings the whole library: the covers show as they arrive, and
   the books can be read as soon as they are in.

To return to the Kindle's own home, use Settings › Back to the Kindle. The
power button only puts Foliore to sleep.

## Updating

Copy the folders of the new version's zip over the old ones, the same way. The
books, the sign-in and the settings stay.

## Removing

Delete `documents/Foliore.sh` (and `documents/Foliore.sh.sdr`, if it is there)
and the `foliore` folder. That is all Foliore puts on the Kindle.

## Where things are

| On the Kindle | What it is |
| --- | --- |
| `documents/Foliore.sh` | What shows in the library and opens Foliore. |
| `foliore/koreader/` | Foliore: KOReader with Foliore's plugin and patch, and their settings. |
| `foliore/books/`, `foliore/covers/` | The library, kept for reading offline. The Kindle's own library does not list them. |

## If something goes wrong

- **Foliore does not show in the library.** The Kindle does not run scriptlets
  yet: install the hotfix from kindlemodding.org. If it does, restart the Kindle
  (hold the power button, then Restart) so it looks at `documents/` again.
- **A tap shows nothing, or the Kindle's home comes back at once.** Look at
  `foliore/koreader/crash.log`, and open an issue with it.
