# Companion stub launchers (#4848)

LTvLauncher (this fork's base) can only put a tile on the home screen for a
*real installed package* — its `apps` table is keyed by `package_name`, and
`launchApp()` resolves that package's own launch intent
(`getLeanbackLaunchIntentForPackage` then `getLaunchIntentForPackage`). It has
no concept of a "web bookmark" or "alias" tile.

Hannibal's ruling (2026-12-03 16:14 CT) needs two tiles neither upstream app
can supply directly:

- **Live TV** — a dedicated tile distinct from the "Moonfin" tile. #4849
  tested 4 deep-link URI forms into Moonfin's live-TV guide
  (`moonfin:///live-tv/guide`, `moonfin://live-tv/guide`, `moonfin://livetv`,
  `moonfin://open/live-tv/guide`); none navigated past Moonfin's Home screen.
  Per the card's own fallback clause ("otherwise open Moonfin and note the
  gap"), `livetv_stub` just opens Moonfin — but as its OWN package, so it can
  carry its own icon/label and sit first in the row as the ruling asks.
- **NostalgiaTV** — no native Android app exists (#4849). `nostalgiatv_stub`
  is a one-Activity WebView pointed at
  `https://nostalgiatv.thelodge.network/`.

Both are deliberately tiny (one Activity, no dependencies beyond the Android
framework) and hand-built with raw SDK tools (`aapt2`/`d8`/`apksigner`/
`zipalign`) rather than a second Gradle/Flutter project, because neither has
UI beyond "redirect once." `build.sh` in each directory does the four-tool
build; run it, then `adb install -r <dir>/out/*.apk`.

Once installed, the launcher's `apps`/`apps_categories` tables need a row for
the new package_name (see `../scripts/lodge_tv_layout.sql` — the Lodge-row
layout is declared there and applied with
`adb shell sqlite3 <db path> < lodge_tv_layout.sql` after `am force-stop
com.leanbitlab.ltvL`, since the launcher caches its drift db connection and a
live edit under its feet needs a restart to be read, same as any sqlite
writer/reader split).
