#!/bin/sh
# ./deploy.sh ~/Downloads/15413_1_dial.zip   đè zip tự build lên cache của Mibro Fit
# Trả lại bản gốc: ./deploy.sh ../dump/dial/15413_1_dial.zip
# Sau đó trong app: mở face "Abstract", bấm xoá rồi Installation.
set -eu
adb ${ANDROID_SERIAL:+-s "$ANDROID_SERIAL"} push "${1:?thiếu file zip}" \
  /sdcard/Android/data/com.xiaoxun.xunoversea.mibrofit/files/DCIM/dial/15413_1_dial.zip
