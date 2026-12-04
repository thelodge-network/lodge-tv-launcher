# ha_info_strip

Standalone Flutter package: the top info strip for the Lodge great-room
Ugoos TV launcher. Built for Directus **#4850** (lane C of **#4848**), which
explicitly does not wait on the launcher fork existing yet -- this package
is meant to be dropped into that fork's tree (its own folder/branch is
fine) once #4848 has one.

## What it shows

One line, white-on-dark, high contrast:

```
72°F   3:45 PM   Wed, Dec 3          (MIN 2 - LAK 1   <- only while a game is live)
```

- **Temp**: outside temperature from the Lodge Tempest weather station via
  Home Assistant (`sensor.lodge_great_room_kitchen_sensor_tempest_temperature`
  -- looked up live against the real HA instance on 2026-12-03, not guessed).
- **Time / date**: local device clock, ticks every second, independent of
  HA entirely.
- **Wild score**: `sensor.wild_score` (e.g. `"MIN 2 - LAK 1"`), appended
  only while `binary_sensor.wild_game_live` is `on`. Both are the existing
  wild-gameday sensors the card asked this to use -- nothing new added to
  HA for this.

## Fail-soft, by construction

- Temp shows `--°F` if HA is unreachable or the entity is unavailable.
  The clock keeps ticking regardless -- it never depends on a successful
  HA call.
- The Wild score segment simply doesn't render if HA can't be reached
  while a game is live; it does not freeze on a stale value or crash.
- `HaClient` catches every exception (timeout, DNS/socket failure, bad
  JSON, non-200) in one place and turns it into `null`/`false` -- see
  `lib/src/ha_client.dart`'s docstring. No caller above it ever sees an
  exception from an HA read.

## Polling cadence (per the card's spec)

- Outside temp + the (cheap) game-live flag: every 5 minutes
  (`InfoStripCadence.slow`).
- Wild score: every 30 seconds, **only** while a game is live
  (`InfoStripCadence.fast`). Going live between slow ticks triggers one
  immediate fast refresh so the score doesn't wait up to 5 minutes to
  first appear.

## The HA credential

A dedicated, read-only HA user was minted for this widget -- never a
shared/admin token, per the card's "he is not a token proxy" instruction:

- HA user: **Ugoos TV Info Strip** (`system-read-only` group). Verified
  live: it can read states, and a write service call against it gets a
  plain `401` -- it genuinely cannot change anything in the house.
- The long-lived access token (plus the HA URL and the account's own
  login password, needed only to re-mint if the token is ever lost) is
  filed in Vaultwarden as **`lodge-haos - ugoos-tv-info-strip`**, in the
  *Agents & Tokens* collection -- one vault item for this one consumer,
  per the estate's one-tool-one-item convention. Nothing is hardcoded in
  this repo.

## Running the demo

```
cd example
flutter pub get
flutter run \
  --dart-define=HA_URL=<ha_url from the vault item above> \
  --dart-define=HA_TOKEN=<token from the vault item above>
```

Running with no `--dart-define` at all is also a valid way to exercise the
fail-soft path end to end: the strip renders `--°F` and a ticking clock,
and never crashes.

## Tests

```
flutter test
```

- `test/ha_client_test.dart` -- pure HTTP-layer tests against
  `package:http`'s `MockClient` (no real network): temperature parsing,
  and that a 401 / 500 / thrown connection error / malformed body all
  degrade to `null`/`false`, never an exception.
- `test/info_strip_model_test.dart` -- the polling controller's logic:
  the fast timer is a true no-op while no game is live, going live mid
  slow-tick fires one immediate fast refresh, and the score clears the
  moment the game goes off live.
- `test/info_strip_widget_test.dart` -- renders the actual widget tree
  against a fake `HaReader` and asserts: dash-on-no-data, real temp once
  answered, the wild score segment is hidden unless live, the segment's
  color is the Wild accent while live, a reader that *throws outright*
  never reaches the widget tree (dash + `tester.takeException()` is
  null), the background/text colors are genuinely high-contrast
  (luminance asserted, not just a color-name match), and the clock timer
  fires independent of HA answering at all.

## Vendoring into #4848

1. Copy this directory's `lib/` (and optionally `example/`) into the
   forked launcher's tree, as its own package (local `path:` dependency
   is fine, same as this package's own `example/`).
2. Drop `HaInfoStrip.fromConfig(HaConfig(baseUrl: ..., token: ...))` (or
   build an `InfoStripController` once and share it) into the top of the
   launcher's home screen, above the local-first app row.
3. Read the HA URL + token from the same Vaultwarden item
   (`lodge-haos - ugoos-tv-info-strip`) rather than minting a second one.
