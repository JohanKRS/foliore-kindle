# Installing Foliore on a Kindle

Read [Use it at your own risk](../README.md#use-it-at-your-own-risk) first.

## What you need

- **A jailbroken Kindle on firmware 5.16.3 or later** that runs scriptlets: `.sh`
  files in `documents/` that show in the Kindle's library as books and run when
  tapped. A jailbreak made with [kindlemodding.org](https://kindlemodding.org/)'s
  guide, with its hotfix, has them. If KOReader installed with KPM
  (`;kpm install koreader`) shows in your library as a book, you have them too.
- **Your [Foliore](https://github.com/JohanKRS/foliore-web)**, on an HTTPS address
  with a valid certificate (see [Installing](#installing)).
- A computer and the Kindle's USB cable. On a Mac, newer Kindles need an MTP app
  such as [OpenMTP](https://openmtp.ganeshrvel.com/) to show their files.

Foliore brings its own KOReader, in its own folder. A KOReader you already have
(`koreader/`) is not touched, and both can stay on the Kindle.

## Installing

1. For a published version, unzip the package from
   [Releases](https://github.com/JohanKRS/foliore-kindle/releases). Development
   builds are available in a successful [CI run](https://github.com/JohanKRS/foliore-kindle/actions/workflows/ci.yml)
   under **Artifacts → foliore-kindle**. Unzip the artifact first and then the inner application ZIP.
2. Back up `documents` (including annotation folders) before a first device test.
   Connect by USB and open the storage that already contains `documents`.
3. Copy `foliore/` to the storage root. Open the Kindle’s existing `documents/`
   and copy **only the file** `Foliore.sh` into it.
4. Eject the Kindle and look in **Library** for Foliore. After USB, the Kindle
   indexes its files again, and Foliore can take a few minutes to show up: this
   is normal, wait for it.
5. Tap it. With Wi-Fi on, type your Foliore's address and the code from
   Settings › Devices › Connect a device on the web (or your user name and
   password, once).
6. The first sync brings the whole library: the covers show as they arrive, and
   the books can be read as soon as they are in.

Use **Back to the Kindle** on the sign-in screen or in Settings. With a device
PIN, sleep closes Foliore so Amazon can handle unlocking. Reopen the book from
the library afterward. The launcher leaves update services alone. Without a
PIN the power button puts the reader to sleep as usual.

Use the HTTPS address of your server with a trusted certificate matching its
name. On a first test, use a small library and check opening, leaving, offline
reading, sleep and wake. Low free space pauses downloads and keeps previous
copies.


## Updating

Foliore updates itself from this repository's releases. Once a day, after a
sync, it asks GitHub for the latest release and downloads it in the
background (the app alone, about 2 MB, or the whole package when the release
comes with another KOReader), checked against the SHA-256 GitHub gives for
the file. The library then says **Version 0.2.0 ready · Update**: Update
shows what the new version brings (the titles of its changes, from this
repository's changelog, in English), and Update there restarts Foliore on it in
a few seconds; otherwise the new version is used the next time Foliore opens. The version it replaced is kept, and comes back by
itself if the new one does not start. Settings › About shows the version, and a
tap on it asks GitHub at once. The books, the sign-in and the settings stay;
only GitHub is asked, with nothing of your account.

By hand: copy the new version's `foliore/` folder over the old one. The books,
the sign-in and the settings stay. After you eject the Kindle, it indexes its
files again, and Foliore can take a few minutes to come back to the library;
an update from the app itself does not have this wait. Leave `documents/Foliore.sh` alone: when a
new version brings a new one, Foliore puts it in place by itself when it
starts. Copying it over USB makes the Kindle index it again as an ordinary
file, and the library loses Foliore's cover or the item itself until the
jailbreak's scriptlet support is refreshed (in Jobman, update the jailbreak's
environment, then restart the Kindle).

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

- **Foliore does not show in the library.** Eject USB, select Library, clear
  filters, and check that the file is `documents/Foliore.sh` directly under
  the existing folder. Allow indexing to finish: after USB it can take a few
  minutes. This ZIP supplies a scriptlet.
  Opening Jobman with its KPM command is supported and does not register a
  Foliore command. Véra installs its hotfix automatically.
- **A tap shows nothing, or the Kindle's home comes back at once.** Look at
  `foliore/koreader/crash.log`, and open an issue with it.
