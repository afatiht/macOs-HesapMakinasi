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

# --- Otomatik güncelleme, uçtan uca -------------------------------------------------------
# Kurulu uygulama, yerel bir sunucudan "yeni sürüm" (99.0.0) duyurusunu alır; DMG'yi indirip
# doğrulamalı, kendini yenisiyle değiştirmeli ve yeniden başlamalıdır.
UPDATE_STATUS=0
T="$(mktemp -d)"
mkdir -p "$T/Applications" "$T/yeni" "$T/feed"
cp -R "$APP" "$T/Applications/"
cp -R "$APP" "$T/yeni/"
INSTALLED="$T/Applications/Hesap Makinası.app"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString 99.0.0" "$T/yeni/Hesap Makinası.app/Contents/Info.plist"
codesign --force --sign - "$T/yeni/Hesap Makinası.app"
hdiutil create -volname "Hesap Makinası" -srcfolder "$T/yeni" -ov -format UDZO "$T/feed/HesapMakinasi-99.0.0.dmg" >/dev/null
SHA="$(shasum -a 256 "$T/feed/HesapMakinasi-99.0.0.dmg" | cut -d' ' -f1)"
cat > "$T/feed/latest.json" <<JSON
{
  "tag_name": "v99.0.0",
  "html_url": "http://127.0.0.1:8765/",
  "assets": [{
    "name": "HesapMakinasi-99.0.0.dmg",
    "url": "http://127.0.0.1:8765/HesapMakinasi-99.0.0.dmg",
    "browser_download_url": "http://127.0.0.1:8765/HesapMakinasi-99.0.0.dmg",
    "digest": "sha256:$SHA"
  }]
}
JSON
( cd "$T/feed" && exec python3 -m http.server 8765 --bind 127.0.0.1 >/dev/null 2>&1 ) &
SERVER_PID=$!
sleep 1

BEFORE="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$INSTALLED/Contents/Info.plist")"
defaults write com.afatiht.hesapmakinasi updateFeedURL "http://127.0.0.1:8765/latest.json"
echo "UPDATE: kurulu sürüm $BEFORE, sunucudaki sürüm 99.0.0"
open "$INSTALLED"

AFTER="$BEFORE"
for _ in $(seq 1 60); do
  AFTER="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$INSTALLED/Contents/Info.plist" 2>/dev/null || echo "?")"
  [ "$AFTER" = "99.0.0" ] && break
  sleep 1
done
sleep 3
RUNNING="$(pgrep -fl "$T/Applications" | head -1 || true)"
LEFTOVER="$(ls -A "$T/Applications" | grep -v '^Hesap Makinası.app$' || true)"
if [ "$AFTER" = "99.0.0" ]; then echo "UPDATE: GEÇTİ  uygulama 99.0.0 sürümüne güncellendi"; else echo "UPDATE: KALDI  sürüm değişmedi ($AFTER)"; UPDATE_STATUS=1; fi
if [ -n "$RUNNING" ]; then echo "UPDATE: GEÇTİ  güncellemeden sonra yeniden başladı"; else echo "UPDATE: KALDI  uygulama yeniden başlamadı"; UPDATE_STATUS=1; fi
if [ -z "$LEFTOVER" ]; then echo "UPDATE: GEÇTİ  geçici dosya kalmadı"; else echo "UPDATE: KALDI  artık dosyalar: $LEFTOVER"; UPDATE_STATUS=1; fi
if codesign --verify --deep --strict "$INSTALLED" 2>/dev/null; then echo "UPDATE: GEÇTİ  güncellenen paketin imzası geçerli"; else echo "UPDATE: KALDI  imza geçersiz"; UPDATE_STATUS=1; fi

pkill -x HesapMakinasi || true
kill "$SERVER_PID" 2>/dev/null || true
defaults delete com.afatiht.hesapmakinasi updateFeedURL >/dev/null 2>&1 || true
if [ "$UPDATE_STATUS" != "0" ]; then
  echo "----- geliştirici günlüğü (güncelleme) -----"
  grep "güncelleme" /tmp/hesap-debug.log 2>/dev/null | tail -n 40 || true
  STATUS=1
fi
rm -rf "$T"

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
