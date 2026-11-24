#!/bin/bash
# Uygulamayı derler ve "build/Hesap Makinası.app" paketini oluşturur.
# Gereksinim: macOS 13+ ve Xcode (ya da Xcode Komut Satırı Araçları).
#
#   ./scripts/build-app.sh              # Apple Silicon + Intel (universal)
#   ARCHS=arm64 ./scripts/build-app.sh  # yalnızca bu Mac'in mimarisi (daha hızlı)
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Hesap Makinası"
EXECUTABLE="HesapMakinasi"
# Sürüm: VERSION dosyasındaki "ana.alt" + işleme (commit) sayısı → 1.1.42
VERSION="${APP_VERSION:-$(tr -d '[:space:]' < VERSION).$(git rev-list --count HEAD 2>/dev/null || echo 0)}"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
ARCHS="${ARCHS:-arm64 x86_64}"
APP="build/$APP_NAME.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

BINARIES=()
for ARCH in $ARCHS; do
  echo "==> Derleniyor: $ARCH"
  swift build -c release --arch "$ARCH"
  BINARIES+=("$(swift build -c release --arch "$ARCH" --show-bin-path)/$EXECUTABLE")
done

echo "==> Paket hazırlanıyor: $APP"
lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/$EXECUTABLE"
iconutil -c icns Resources/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD_NUMBER/" Resources/Info.plist > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Geliştirici kimliği olmadan "ad-hoc" imza: Apple Silicon'da çalışabilmesi için gereklidir.
codesign --force --sign - "$APP"
codesign --verify --verbose "$APP"

lipo -info "$APP/Contents/MacOS/$EXECUTABLE"
echo "==> Tamam: $APP  (sürüm $VERSION, derleme $BUILD_NUMBER)"
