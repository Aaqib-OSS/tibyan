#!/usr/bin/env bash
# Composes every store's screenshot set from the raw captures of
# integration_test/store_shots_test.dart (see tools/store/README.md).
#
#   tools/store/compose_all.sh <shots-dir>
#
# <shots-dir> holds the raw folders (raw-iphone, raw-android, raw-tab7,
# raw-tab10, raw-ipad-land, raw-desktop) and receives one folder per set.
set -euo pipefail
S=${1:?usage: compose_all.sh <shots-dir>}
T=docs/brand/store/templates
C="python3 tools/store/compose_store_shots.py"
cd "$(dirname "$0")/../.."

for L in ar en; do
  $C $T/iphone_6.3/1206x2622 "$S/raw-iphone" "$S/iphone-6.3/$L" --lang $L
  $C $T/ipad_13/2752x2064 "$S/raw-ipad-land" "$S/ipad-13/$L" --lang $L
  $C $T/mac/2880x1800 "$S/raw-desktop" "$S/mac/$L" --lang $L --desktop
  # Windows and Linux: the same desktop captures in a plain window.
  $C $T/mac/2880x1800 "$S/raw-desktop" "$S/desktop-window/$L" --lang $L --desktop --window
  # Google Play and AppGallery take eight per type.
  $C $T/android_phone/1080x1920 "$S/raw-android" "$S/play-phone-8/$L" --lang $L --eight
  $C $T/android_tablet_7/1200x1920 "$S/raw-tab7" "$S/play-tab7/$L" --lang $L --eight
  $C $T/android_tablet_10/1600x2560 "$S/raw-tab10" "$S/play-tab10/$L" --lang $L --eight
done
