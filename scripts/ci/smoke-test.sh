#!/bin/bash
# CI duman testi: uygulamayı açar, scripts/ci/uitest.swift ile kullanır ve
# DMG penceresinin görüntüsünü alır. Çıktılar build/snapshots/ui klasörüne yazılır.
set -uo pipefail
cd "$(dirname "$0")/../.."

OUT="build/snapshots/ui"
APP="build/Hesap Makinası.app"
mkdir -p "$OUT"

# Temiz bir ilk açılış için önceki ayarlar silinir.
defaults delete com.afatiht.hesapmakinasi >/dev/null 2>&1 || true
rm -rf "$HOME/Library/Application Support/HesapMakinasi"

swiftc -O scripts/ci/uitest.swift -o build/uitest || exit 1

# Uygulamanın geliştirici günlüğü açılır (olay sırasını incelemek için).
rm -f /tmp/hesap-debug.log
defaults write com.afatiht.hesapmakinasi debugLogPath /tmp/hesap-debug.log

open "$APP"
sleep 2
build/uitest "$OUT"
STATUS=$?
pkill -x HesapMakinasi || true

if [ "$STATUS" != "0" ] || [ "${SHOW_DEBUG_LOG:-0}" = "1" ]; then
  echo "----- geliştirici günlüğü (son 220 satır) -----"
  tail -n 220 /tmp/hesap-debug.log 2>/dev/null || true
  echo "----------------------------------------------"
fi

DMG="$(ls build/*.dmg 2>/dev/null | head -1)"
if [ -n "$DMG" ]; then
  if hdiutil attach "$DMG" -noautoopen >/dev/null; then
    VOLUME="/Volumes/Hesap Makinası"
    ls -la "$VOLUME"
    open "$VOLUME"
    sleep 4
    screencapture -x "$OUT/09-dmg.png"
    hdiutil detach "$VOLUME" -force >/dev/null || true
  fi
fi

ls -la "$OUT"
exit "$STATUS"
