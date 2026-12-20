#!/usr/bin/env bash
# Build separate arm64 / x86_64 .app bundles + DMGs, then install ONLY the host
# architecture to /Applications. Usage: bash Scripts/make_dmg.sh
# Override arches with: SLIDRAMA_ARCHS="arm64" or "x86_64" or "arm64 x86_64"
set -euo pipefail
cd "$(dirname "$0")/.."
PROJ="$(pwd)"
HOST_ARCH="$(uname -m)"
case "$HOST_ARCH" in arm64|x86_64) ;; *) HOST_ARCH="arm64" ;; esac
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' /Applications/Slidrama.app/Contents/Info.plist 2>/dev/null || /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PROJ/build/Slidrama.app/Contents/Info.plist" 2>/dev/null || echo 0.4.0)"
ARCHS="${SLIDRAMA_ARCHS:-arm64 x86_64}"
DMGS=()

for ARCH in $ARCHS; do
  echo "==> package $ARCH"
  rm -rf "$PROJ/build/install-$ARCH"
  SLIDRAMA_ARCH="$ARCH" bash Scripts/build_app.sh "$PROJ/build/install-$ARCH"
  APP="$PROJ/build/Slidrama.app"
  STAGE="$PROJ/build/dmg-stage-$ARCH"
  DMG="$PROJ/build/Slidrama-${VERSION}-${ARCH}.dmg"
  rm -rf "$STAGE"
  mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/Slidrama.app"
  ln -s /Applications "$STAGE/Applications"
  rm -f "$DMG"
  hdiutil create -volname "Slidrama ${VERSION} (${ARCH})" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
  hdiutil verify "$DMG" >/dev/null
  echo "DMG: $DMG ($(lipo -archs "$APP/Contents/MacOS/Slidrama"))"
  DMGS+=("$DMG")
  rm -rf "$PROJ/build/install-$ARCH" "$STAGE"
done

echo "==> install host architecture ($HOST_ARCH) to /Applications"
SLIDRAMA_ARCH="$HOST_ARCH" bash Scripts/build_app.sh /Applications
echo "==> done:"
ls -lh "${DMGS[@]}"
