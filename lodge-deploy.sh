#!/usr/bin/env bash
# lodge-deploy.sh — Build Lodge TV launcher and sideload to great-room Ugoos box.
# Run on lodge-bad-boy. No Flutter install needed; builds via GitHub Actions CI.
# Card: #4848

set -euo pipefail

REPO="thelodge-network/lodge-tv-launcher"
BOX="10.0.100.68:5555"
PKG="com.leanbitlab.ltvL"
APK_NAME="lodge-tv-armeabi-v7a"
ARTIFACT="lodge-tv-armeabi-v7a-release.apk"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAYOUT_SQL="$HERE/scripts/lodge_tv_layout.sql"
COMPANION_DIR="$HERE/companion_apps"
STOCK_APK="/home/GeneralMayhem/apps/lodge-tv-launcher/apk/v2026.11.28/LTvLauncher-universal-release.apk"

usage() {
  echo "Usage: $0 [--skip-build] [--skip-db] [--skip-companions] | --rollback"
  echo "  --skip-build       Download latest artifact instead of triggering a new build"
  echo "  --skip-db          Skip pushing the Lodge DB layout config"
  echo "  --skip-companions  Skip (re)installing the Live TV / NostalgiaTV stub apps"
  echo "  --rollback         Restore the interim stock LTvLauncher build and exit"
  exit 1
}

SKIP_BUILD=0
SKIP_DB=0
SKIP_COMPANIONS=0
ROLLBACK=0
for arg in "$@"; do
  case $arg in
    --skip-build) SKIP_BUILD=1 ;;
    --skip-db) SKIP_DB=1 ;;
    --skip-companions) SKIP_COMPANIONS=1 ;;
    --rollback) ROLLBACK=1 ;;
    *) usage ;;
  esac
done

assert_not_playing() {
  # Never push over an active Moonfin viewing session (Hannibal's 2026-12-03
  # 16:46 CT instruction: "don't push mid-viewing").
  local active
  active=$(adb -s "$BOX" shell dumpsys media_session 2>/dev/null | \
    awk '/package=org.moonfin.androidtv/{p=1} p&&/active=/{print; exit}')
  if [[ "$active" == *"active=true"* ]]; then
    echo "[lodge-deploy] REFUSING: Moonfin media session is active=true (someone is watching). Aborting." >&2
    exit 2
  fi
  echo "[lodge-deploy] Moonfin media session check: not actively playing. Proceeding."
}

if [[ $ROLLBACK -eq 1 ]]; then
  adb connect "$BOX"
  adb -s "$BOX" wait-for-device
  assert_not_playing
  echo "[lodge-deploy] ROLLBACK: force-stopping, uninstalling current build, reinstalling stock v2026.11.28..."
  adb -s "$BOX" shell am force-stop "$PKG"
  adb -s "$BOX" uninstall "$PKG" || true
  adb -s "$BOX" install "$STOCK_APK"
  adb -s "$BOX" shell "cmd role add-role-holder android.app.role.HOME $PKG 0"
  adb -s "$BOX" shell "am start -n $PKG/.MainActivity"
  echo "[lodge-deploy] Rollback complete: stock v2026.11.28 reinstalled and set as HOME."
  exit 0
fi

# --- 1. Trigger GitHub Actions build (unless skipping) ---
if [[ $SKIP_BUILD -eq 0 ]]; then
  echo "[lodge-deploy] Triggering CI build..."
  gh workflow run lodge-deploy.yml --repo "$REPO"
  echo "[lodge-deploy] Waiting for build to start..."
  sleep 15
  RUN_ID=$(gh run list --repo "$REPO" --workflow=lodge-deploy.yml --limit 1 --json databaseId --jq '.[0].databaseId')
  echo "[lodge-deploy] Watching run $RUN_ID..."
  gh run watch "$RUN_ID" --repo "$REPO"
else
  echo "[lodge-deploy] Skipping build, using latest artifact."
  RUN_ID=$(gh run list --repo "$REPO" --workflow=lodge-deploy.yml --limit 1 --json databaseId --jq '.[0].databaseId')
fi

# --- 2. Download the APK artifact ---
WORK_DIR=$(mktemp -d)
trap "rm -rf $WORK_DIR" EXIT
echo "[lodge-deploy] Downloading artifact from run $RUN_ID..."
gh run download "$RUN_ID" --repo "$REPO" --name "$APK_NAME" --dir "$WORK_DIR"
APK_PATH="$WORK_DIR/$ARTIFACT"

if [[ ! -f "$APK_PATH" ]]; then
  echo "[lodge-deploy] ERROR: APK not found at $APK_PATH" >&2
  exit 1
fi
echo "[lodge-deploy] APK: $APK_PATH ($(du -sh "$APK_PATH" | cut -f1))"

# --- 3. Connect to box ---
adb connect "$BOX"
adb -s "$BOX" wait-for-device
assert_not_playing

# --- 4. Uninstall existing (signature mismatch requires reinstall) ---
INSTALLED=$(adb -s "$BOX" shell pm list packages | grep "^package:$PKG$" || true)
if [[ -n "$INSTALLED" ]]; then
  echo "[lodge-deploy] Uninstalling existing $PKG..."
  adb -s "$BOX" shell am force-stop "$PKG"
  adb -s "$BOX" uninstall "$PKG"
fi

# --- 5. Install Lodge APK ---
echo "[lodge-deploy] Installing Lodge TV APK..."
adb -s "$BOX" install "$APK_PATH"

# --- 5b. Install the Live TV / NostalgiaTV companion stubs (idempotent) ---
if [[ $SKIP_COMPANIONS -eq 0 ]]; then
  echo "[lodge-deploy] Installing companion stub launchers..."
  "$COMPANION_DIR/build.sh" all
  adb -s "$BOX" install -r "$COMPANION_DIR/livetv_stub/out/livetv_stub.apk"
  adb -s "$BOX" install -r "$COMPANION_DIR/nostalgiatv_stub/out/nostalgiatv_stub.apk"
fi

# --- 6. Push Lodge layout DB config (unless skipping) ---
if [[ $SKIP_DB -eq 0 ]]; then
  DB_SRC=$(mktemp /tmp/lodge-tv-layout-XXXXXX.sqlite)
  rm -f "$DB_SRC"
  echo "[lodge-deploy] Generating Lodge DB layout from $LAYOUT_SQL..."
  sqlite3 "$DB_SRC" < "$LAYOUT_SQL"
  echo "[lodge-deploy] Pushing Lodge DB layout config..."
  adb -s "$BOX" root
  sleep 1
  adb -s "$BOX" shell am force-stop "$PKG"
  sleep 1
  adb -s "$BOX" shell "rm -f /data/data/$PKG/app_flutter/db.sqlite-wal /data/data/$PKG/app_flutter/db.sqlite-shm"
  adb -s "$BOX" shell "mkdir -p /data/data/$PKG/app_flutter"
  adb -s "$BOX" push "$DB_SRC" "/data/data/$PKG/app_flutter/db.sqlite"
  PKG_UID=$(adb -s "$BOX" shell "stat -c '%u' /data/data/$PKG" | tr -d '\r')
  # Chown the directory too: adb push as root leaves it owned by root,
  # and the app process (u0_a86) can't create WAL files in a root-owned dir.
  adb -s "$BOX" shell "chown $PKG_UID:$PKG_UID /data/data/$PKG/app_flutter /data/data/$PKG/app_flutter/db.sqlite"
  rm -f "$DB_SRC"
fi

# --- 7. Screenshot BEFORE setting HOME (so a bad build is caught before it takes over) ---
adb -s "$BOX" shell "am start -n $PKG/.MainActivity"
sleep 3
SCREEN_DIR="/home/GeneralMayhem/apps/lodge-tv-launcher/screens"
STAMP=$(date +%F-%H%M%S)
adb -s "$BOX" exec-out screencap -p > "/tmp/lodge-tv-$STAMP-prehome.png" || true
echo "[lodge-deploy] Pre-HOME screenshot: /tmp/lodge-tv-$STAMP-prehome.png"

# --- 8. Set as HOME role ---
echo "[lodge-deploy] Setting $PKG as HOME..."
adb -s "$BOX" shell "cmd role add-role-holder android.app.role.HOME $PKG 0"

echo "[lodge-deploy] Done."
echo ""
echo "REVERT (never uninstall, this reinstalls the interim stock build):"
echo "  $0 --rollback"
echo "  (equivalent by hand: adb -s $BOX shell am force-stop $PKG && adb -s $BOX uninstall $PKG && adb -s $BOX install $STOCK_APK && adb -s $BOX shell 'cmd role add-role-holder android.app.role.HOME $PKG 0')"
