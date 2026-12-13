#!/usr/bin/env bash
# =====================================================================
# FullyFilled — App Store / weboldal screenshotok szimulátorból
#
# Használat (a projekt gyökeréből, macOS-en, Xcode-dal):
#   ./Scripts/screenshots.sh            # német (de_AT), iPhone 17 Pro Max
#   ./Scripts/screenshots.sh en         # angol
#   ./Scripts/screenshots.sh hu "iPhone 17 Pro"
#
# Mit csinál:
#   1. DEBUG buildet fordít (csak abban fut a demóadat),
#   2. tiszta telepítést végez (így a demóadat friss),
#   3. Apple-konvenció szerinti státuszsort állít be (9:41, teli akku, teljes jel),
#   4. a kért nyelven indítja az appot,
#   5. Enterre készít egy-egy screenshotot a Screenshots/<nyelv>/ mappába.
#
# App Store-hoz a 6,9"-os iPhone méret (pl. iPhone 17 Pro Max) kötelező.
# Ha az app iPadet is támogat (TARGETED_DEVICE_FAMILY = 1,2), iPad-screenshot is kell.
# =====================================================================
set -euo pipefail

LANG_CODE="${1:-de}"
DEVICE="${2:-iPhone 17 Pro Max}"
SCHEME="FullyFilled"
BUNDLE_ID="com.lakatos.fullyfilled"

case "$LANG_CODE" in
  de) LOCALE="de_AT" ;;
  en) LOCALE="en_AT" ;;
  hu) LOCALE="hu_HU" ;;
  *)  LOCALE="${LANG_CODE}" ;;
esac

OUT="Screenshots/${LANG_CODE}"
mkdir -p "$OUT"

echo "▸ Szimulátor indítása: $DEVICE"
xcrun simctl boot "$DEVICE" 2>/dev/null || true
open -a Simulator

echo "▸ DEBUG build…"
xcodebuild -scheme "$SCHEME" -configuration Debug \
  -destination "platform=iOS Simulator,name=$DEVICE" \
  -derivedDataPath build/screenshots -quiet build

APP_PATH="$(find build/screenshots/Build/Products/Debug-iphonesimulator -maxdepth 1 -name '*.app' | head -1)"
[ -n "$APP_PATH" ] || { echo "Nem található a lefordított .app"; exit 1; }

echo "▸ Tiszta telepítés (friss demóadat)"
xcrun simctl uninstall booted "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl install booted "$APP_PATH"

echo "▸ Státuszsor: 9:41, teli akku"
xcrun simctl status_bar booted override \
  --time "9:41" --batteryState charged --batteryLevel 100 \
  --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4

echo "▸ Indítás: $LANG_CODE ($LOCALE)"
xcrun simctl launch booted "$BUNDLE_ID" -AppleLanguages "($LANG_CODE)" -AppleLocale "$LOCALE" >/dev/null

echo
echo "A demóadat kb. 2 mp múlva jelenik meg. Navigálj a kívánt képernyőre,"
echo "majd nyomj Entert a screenshothoz (q + Enter: kilépés)."
n=1
while true; do
  read -r -p "[$n] Enter = screenshot, q = kész: " ans
  [ "$ans" = "q" ] && break
  f="$OUT/$(printf '%02d' "$n").png"
  xcrun simctl io booted screenshot "$f" >/dev/null
  echo "   ✓ $f"
  n=$((n+1))
done

xcrun simctl status_bar booted clear
echo "Kész. A képek: $OUT/"
