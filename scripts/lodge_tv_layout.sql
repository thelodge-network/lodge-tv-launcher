-- Lodge great-room Ugoos layout (#4848).
--
-- Self-contained: running `sqlite3 db.sqlite < this-file` against an EMPTY
-- file produces the launcher's full on-device db from scratch (schema +
-- data), so this is the one source of truth for the layout -- never hand-
-- edit the live db.sqlite directly and call it done.
--
-- Row order is Hannibal's ruling (#4848 hannibal_directive, 2026-12-03
-- 16:14 CT): "IPTV hooks into our on prem shit" -- Live TV counts as local.
-- Proposed local row order: Live TV, Moonfin (movies/series), NostalgiaTV,
-- Jellyfin client (backup).
--
-- Live TV and NostalgiaTV are the companion stub launchers in
-- ../companion_apps/ (network.thelodge.livetv, network.thelodge.nostalgiatv)
-- -- see that directory's README for why neither can be a plain deep link
-- or a generic Chrome tile.

PRAGMA user_version = 8;

CREATE TABLE IF NOT EXISTS "apps" ("package_name" TEXT NOT NULL, "name" TEXT NOT NULL, "version" TEXT NOT NULL, "hidden" INTEGER NOT NULL DEFAULT 0 CHECK ("hidden" IN (0, 1)), "last_launched_at" INTEGER NULL, PRIMARY KEY ("package_name"));
CREATE TABLE IF NOT EXISTS "categories" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "name" TEXT NOT NULL, "sort" INTEGER NOT NULL DEFAULT 0, "type" INTEGER NOT NULL DEFAULT 0, "row_height" INTEGER NOT NULL DEFAULT 110, "columns_count" INTEGER NOT NULL DEFAULT 6, "order" INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS "apps_categories" ("category_id" INTEGER REFERENCES categories(id) ON DELETE CASCADE, "app_package_name" TEXT REFERENCES apps(package_name) ON DELETE CASCADE, "order" INTEGER NOT NULL, PRIMARY KEY ("category_id", "app_package_name"));
CREATE TABLE IF NOT EXISTS "launcher_spacers" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "height" INTEGER NOT NULL, "order" INTEGER NOT NULL);

-- Rows (0=Lodge local-first, 1=TV Apps, 2=Non-TV Apps). "Lodge" sorts first.
INSERT INTO categories (id, name, sort, type, row_height, columns_count, "order") VALUES
  (1, 'TV Apps', 0, 0, 110, 6, 1),
  (2, 'Non-TV Apps', 0, 0, 110, 6, 2),
  (3, 'Lodge', 0, 0, 130, 4, 0);

-- Known installed apps on the great-room Ugoos X5M (#4849 recon + #4848's
-- two companion stubs). hidden=1 keeps an app out of every row (still
-- installed, never uninstalled, per the card's revert discipline) without
-- deleting its row.
INSERT INTO apps (package_name, name, version, hidden) VALUES
  ('com.leanbitlab.ltvL', 'Lodge TV', '2026.12.04-lodge', 1),
  ('com.droidlogic.FileBrower', 'FileBrowser', '4.0', 0),
  ('com.droidlogic.mediacenter', 'Media Center', 'v201510232109', 0),
  ('com.ghisler.android.TotalCommander', 'Total Commander', '3.20', 0),
  ('com.android.tv.settings', 'Settings', '1.0', 0),
  ('com.ionitech.airscreen', 'AirScreen', '2.8.1', 0),
  ('com.android.gallery3d', 'Gallery', '1.1.40030', 0),
  ('com.android.deskclock', 'Clock', '14', 1),
  ('com.uapplication.uplayer', 'UPlayer', '0.6.3', 0),
  ('com.android.documentsui', 'Files', '14', 0),
  ('com.uapplication.launcher', 'ULauncher', '1.7.16', 1),
  ('com.droidlogic.miracast', 'Miracast', '1.3.201401271346', 0),
  ('com.android.vending', 'Play Store', '54.7.11-34 [0] [PR] 1032188197', 0),
  ('com.android.chrome', 'Chrome', '131.0.6778.135', 0),
  ('com.google.android.tv.remote.service', 'Android TV Remote Service', '4.7.377245813', 0),
  ('com.ugoos.ugoos_tv_remote', 'UGOOS Remote Server', '1.3.3', 1),
  ('org.moonfin.androidtv', 'Moonfin', '3.1.1', 0),
  ('org.jellyfin.androidtv', 'Jellyfin', '0.20.1', 0),
  ('network.thelodge.livetv', 'Live TV', '1.0', 0),
  ('network.thelodge.nostalgiatv', 'NostalgiaTV', '1.0', 0);

-- TV Apps row (utility/misc; unchanged from the 2026-12-03 layout except
-- Chrome moves in here from the Lodge row -- NostalgiaTV's own dedicated
-- tile replaces Chrome's role as the ad hoc web-access fallback).
INSERT INTO apps_categories (category_id, app_package_name, "order") VALUES
  (1, 'com.ghisler.android.TotalCommander', 0),
  (1, 'com.ionitech.airscreen', 1),
  (1, 'com.uapplication.uplayer', 2),
  (1, 'com.android.tv.settings', 3),
  (1, 'com.droidlogic.FileBrower', 4),
  (1, 'com.droidlogic.mediacenter', 5),
  (1, 'com.leanbitlab.ltvL', 6),
  (1, 'com.uapplication.launcher', 7),
  (1, 'com.android.chrome', 8);

-- Non-TV Apps row (unchanged from the 2026-12-03 layout).
INSERT INTO apps_categories (category_id, app_package_name, "order") VALUES
  (2, 'com.android.gallery3d', 0),
  (2, 'com.android.deskclock', 1),
  (2, 'com.android.documentsui', 2),
  (2, 'com.droidlogic.miracast', 3),
  (2, 'com.android.vending', 4),
  (2, 'com.google.android.tv.remote.service', 6),
  (2, 'com.ugoos.ugoos_tv_remote', 7);

-- Lodge row: Hannibal's ruled order, Live TV / Moonfin / NostalgiaTV / Jellyfin.
INSERT INTO apps_categories (category_id, app_package_name, "order") VALUES
  (3, 'network.thelodge.livetv', 0),
  (3, 'org.moonfin.androidtv', 1),
  (3, 'network.thelodge.nostalgiatv', 2),
  (3, 'org.jellyfin.androidtv', 3);
