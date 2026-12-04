#!/usr/bin/env bash
# Build + sign the two Lodge companion stub launchers (#4848) with raw SDK
# tools -- no Gradle/Flutter needed, since each is one Activity with no
# dependencies beyond the Android framework itself. See README.md for why
# these exist.
#
# Usage: ./build.sh [livetv_stub|nostalgiatv_stub|all]
set -euo pipefail

SDK="${ANDROID_SDK_ROOT:-/home/GeneralMayhem/android-sdk}"
BUILD_TOOLS="$SDK/build-tools/34.0.0"
PLATFORM="$SDK/platforms/android-34/android.jar"
AAPT2="$BUILD_TOOLS/aapt2"
D8="$BUILD_TOOLS/d8"
APKSIGNER="$BUILD_TOOLS/apksigner"
ZIPALIGN="$BUILD_TOOLS/zipalign"

KEYSTORE="${LODGE_TV_KEYSTORE:-$HOME/secrets/lodge-tv-launcher.jks}"
KEYSTORE_PW_FILE="${LODGE_TV_KEYSTORE_PW_FILE:-$HOME/secrets/.tvks_pw}"
KEY_ALIAS="lodge-tv"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

build_one() {
    local name="$1"
    local dir="$HERE/$name"
    local out="$dir/out"
    local work="$dir/work"
    rm -rf "$work" "$out"
    mkdir -p "$work/gen" "$work/compiled" "$work/classes" "$out"

    echo "== $name: compiling resources =="
    "$AAPT2" compile --dir "$dir/src/main/res" -o "$work/compiled/res.zip"

    echo "== $name: linking (unsigned base APK + R.java) =="
    "$AAPT2" link \
        -I "$PLATFORM" \
        --manifest "$dir/AndroidManifest.xml" \
        -o "$work/base.apk" \
        --java "$work/gen" \
        "$work/compiled/res.zip"

    echo "== $name: compiling java =="
    local java_files
    java_files=$(find "$dir/src/main/java" "$work/gen" -name '*.java')
    javac -d "$work/classes" -classpath "$PLATFORM" -source 11 -target 11 $java_files

    echo "== $name: dexing =="
    "$D8" --output "$work" --lib "$PLATFORM" $(find "$work/classes" -name '*.class')

    echo "== $name: assembling APK =="
    cp "$work/base.apk" "$work/unsigned.apk"
    (cd "$work" && zip -q unsigned.apk classes.dex)

    echo "== $name: zipaligning =="
    "$ZIPALIGN" -f -p 4 "$work/unsigned.apk" "$work/aligned.apk"

    echo "== $name: signing =="
    "$APKSIGNER" sign \
        --ks "$KEYSTORE" \
        --ks-key-alias "$KEY_ALIAS" \
        --ks-pass "file:$KEYSTORE_PW_FILE" \
        --out "$out/$name.apk" \
        "$work/aligned.apk"

    echo "== $name: built $out/$name.apk =="
}

TARGET="${1:-all}"
case "$TARGET" in
    all)
        build_one livetv_stub
        build_one nostalgiatv_stub
        ;;
    livetv_stub|nostalgiatv_stub)
        build_one "$TARGET"
        ;;
    *)
        echo "unknown target: $TARGET (expected livetv_stub, nostalgiatv_stub, or all)" >&2
        exit 1
        ;;
esac
