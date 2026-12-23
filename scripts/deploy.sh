#!/bin/sh
# ./scripts/deploy.sh <zip>   overwrite the matching dial in the Mibro Fit cache
# Roll back: ./scripts/deploy.sh ../dump/dial/15413_1_dial.zip
# Then in the app: open that face, delete it, tap Installation.
set -eu
f=${1:?missing zip file}
name=$(basename "$f" | grep -oE '^[0-9]+_[0-9]+_dial') || { echo "not a dial zip: $f" >&2; exit 1; }
adb ${ANDROID_SERIAL:+-s "$ANDROID_SERIAL"} push "$f" \
  "/sdcard/Android/data/com.xiaoxun.xunoversea.mibrofit/files/DCIM/dial/$name.zip"
