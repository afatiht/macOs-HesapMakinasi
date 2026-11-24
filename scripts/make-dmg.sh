#!/bin/bash
# "build/Hesap Makinası.app" paketinden kurulum DMG'si üretir.
# Önce ./scripts/build-app.sh çalıştırılmış olmalıdır.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Hesap Makinası"
# Sürüm: VERSION dosyasındaki "ana.alt" + işleme (commit) sayısı → 1.1.42
VERSION="${APP_VERSION:-$(tr -d '[:space:]' < VERSION).$(git rev-list --count HEAD 2>/dev/null || echo 0)}"
APP="build/$APP_NAME.app"
DMG="build/HesapMakinasi-$VERSION.dmg"

[ -d "$APP" ] || { echo "Önce ./scripts/build-app.sh çalıştırın." >&2; exit 1; }
rm -f "$DMG"

# Arka planlı, simgeleri yerleştirilmiş pencere için dmgbuild kullanılır
# (Finder'a ihtiyaç duymadığı için CI'da da güvenilir çalışır).
STYLED=0
if [ "${PLAIN_DMG:-0}" != "1" ]; then
  if python3 -m venv build/.venv >/dev/null 2>&1 && build/.venv/bin/pip install --quiet dmgbuild; then
    if build/.venv/bin/dmgbuild -s scripts/dmg-settings.py -D app="$APP" "$APP_NAME" "$DMG"; then
      STYLED=1
    fi
  fi
fi

# dmgbuild kurulamazsa sade bir DMG'ye düşülür.
if [ "$STYLED" != "1" ]; then
  echo "==> dmgbuild kullanılamadı, sade DMG oluşturuluyor"
  STAGE="$(mktemp -d)"
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  rm -f "$DMG"
  hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
  rm -rf "$STAGE"
fi

hdiutil verify "$DMG" >/dev/null
ls -lh "$DMG"
echo "==> Tamam: $DMG"
