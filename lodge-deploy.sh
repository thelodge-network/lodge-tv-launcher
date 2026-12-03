#!/usr/bin/env bash
# lodge-deploy.sh — Build Lodge TV launcher and sideload to great-room Ugoos box.
# Run on lodge-bad-boy. No Flutter install needed; builds via GitHub Actions CI.
# Card: #4848

set -euo pipefail

REPO="thelodge-network/lodge-tv-launcher"
BOX="10.0.1.252:5555"
PKG="com.leanbitlab.ltvL"
APK_NAME="lodge-tv-armeabi-v7a"
ARTIFACT="lodge-tv-armeabi-v7a-release.apk"
DB_SRC="/tmp/ltvl_lodge_configured.sqlite"

usage() {
  echo "Usage: $0 [--skip-build] [--skip-db]"
  echo "  --skip-build  Download latest artifact instead of triggering a new build"
  echo "  --skip-db     Skip pushing the Lodge DB layout config"
  exit 1
}

SKIP_BUILD=0
SKIP_DB=0
for arg in "$@"; do
  case $arg in
    --skip-build) SKIP_BUILD=1 ;;
    --skip-db) SKIP_DB=1 ;;
    *) usage ;;
  esac
done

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

# --- 6. Push Lodge layout DB config (unless skipping) ---
if [[ $SKIP_DB -eq 0 ]]; then
  if [[ -f "$DB_SRC" ]]; then
    echo "[lodge-deploy] Pushing Lodge DB layout config..."
    adb -s "$BOX" root
    sleep 1
    adb -s "$BOX" shell am force-stop "$PKG"
    sleep 1
    adb -s "$BOX" shell "rm -f /data/data/$PKG/app_flutter/db.sqlite-wal /data/data/$PKG/app_flutter/db.sqlite-shm"
    adb -s "$BOX" push "$DB_SRC" "/data/data/$PKG/app_flutter/db.sqlite"
    PKG_UID=$(adb -s "$BOX" shell "stat -c '%u' /data/data/$PKG" | tr -d '\r')
    adb -s "$BOX" shell "chown $PKG_UID:$PKG_UID /data/data/$PKG/app_flutter/db.sqlite"
  else
    echo "[lodge-deploy] WARNING: Lodge DB config not found at $DB_SRC, skipping (layout will reset to default)"
  fi
fi

# --- 7. Set as HOME role ---
echo "[lodge-deploy] Setting $PKG as HOME..."
adb -s "$BOX" shell "cmd role add-role-holder android.app.role.HOME $PKG 0"

# --- 8. Launch ---
adb -s "$BOX" shell "am start -n $PKG/.MainActivity"

echo "[lodge-deploy] Done. Take a screenshot with:"
echo "  adb -s $BOX shell screencap -p /sdcard/screen.png && adb -s $BOX pull /sdcard/screen.png ~/apps/lodge-tv-launcher/screens/\$(date +%F)-after-deploy.png"
echo ""
echo "REVERT: adb -s $BOX shell 'cmd role add-role-holder android.app.role.HOME com.uapplication.launcher 0'"
