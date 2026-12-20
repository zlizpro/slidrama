#!/usr/bin/env bash
# Slidrama (幕演): release build + .app bundle for ONE architecture.
# Usage: bash Scripts/build_app.sh [dest_dir]
#   SLIDRAMA_ARCH=arm64|x86_64  target arch (default: host arch via `uname -m`)
#   ARCH=arm64|x86_64           alias for SLIDRAMA_ARCH
set -euo pipefail

cd "$(dirname "$0")/.."
DEST="${1:-/Applications}"
PROJ="$(pwd)"
HOST_ARCH="$(uname -m)"
case "$HOST_ARCH" in arm64|x86_64) ;; *) HOST_ARCH="arm64" ;; esac
ARCH="${SLIDRAMA_ARCH:-${ARCH:-$HOST_ARCH}}"
case "$ARCH" in
  arm64|x86_64) ;;
  *) echo "ERROR: unsupported arch '$ARCH' (use arm64 or x86_64)" >&2; exit 1 ;;
esac
APP="$PROJ/build/Slidrama.app"
TRIPLE="${ARCH}-apple-macosx14.0"
SCRATCH="$PROJ/.build/$ARCH"

echo "==> swift build -c release ($ARCH)"
swift build -c release --scratch-path "$SCRATCH" --triple "$TRIPLE"
BIN_DIR="$(swift build -c release --scratch-path "$SCRATCH" --triple "$TRIPLE" --show-bin-path)"
BIN="$BIN_DIR/Slidrama"
if [ ! -x "$BIN" ]; then
  echo "ERROR: missing built binary for $ARCH at $BIN" >&2
  exit 1
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN" "$APP/Contents/MacOS/Slidrama"
if ! lipo -verify_arch "$ARCH" "$APP/Contents/MacOS/Slidrama" >/dev/null 2>&1; then
  echo "ERROR: built binary is missing arch $ARCH" >&2
  exit 1
fi
echo "==> binary arch: $(lipo -archs "$APP/Contents/MacOS/Slidrama")"
cp -R "$PROJ/Assets/SlideView" "$APP/Contents/Resources/SlideView"
cp "$PROJ/THIRD_PARTY_NOTICES.md" "$APP/Contents/Resources/THIRD_PARTY_NOTICES.md"
cp "$PROJ/sample/slides.md" "$APP/Contents/Resources/ExampleSlides.md"
cp "$PROJ/Assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

mkdir -p "$APP/Contents/Resources/zh-Hans.lproj" "$APP/Contents/Resources/en.lproj"
cat > "$APP/Contents/Resources/zh-Hans.lproj/InfoPlist.strings" <<'STRINGS'
"CFBundleDisplayName" = "幕演";
"CFBundleName" = "幕演";
"CFBundleTypeName" = "Markdown 幻灯片";
STRINGS
cat > "$APP/Contents/Resources/en.lproj/InfoPlist.strings" <<'STRINGS'
"CFBundleDisplayName" = "Slidrama";
"CFBundleName" = "Slidrama";
"CFBundleTypeName" = "Markdown Slides";
STRINGS

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key><string>Slidrama</string>
	<key>CFBundleDisplayName</key><string>Slidrama</string>
	<key>LSHasLocalizedDisplayName</key><true/>
	<key>CFBundleDevelopmentRegion</key><string>en</string>
	<key>CFBundleLocalizations</key>
	<array>
		<string>zh-Hans</string>
		<string>en</string>
	</array>
	<key>CFBundleIdentifier</key><string>dev.slidrama.app</string>
	<key>CFBundleIconFile</key><string>AppIcon</string>
	<key>CFBundleIconName</key><string>AppIcon</string>
	<key>CFBundleVersion</key><string>0.36.1</string>
	<key>CFBundleShortVersionString</key><string>0.36.1</string>
	<key>CFBundleExecutable</key><string>Slidrama</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>LSMinimumSystemVersion</key><string>14.0</string>
	<key>NSHighResolutionCapable</key><true/>
	<key>CFBundleDocumentTypes</key>
	<array>
		<dict>
			<key>CFBundleTypeName</key><string>Markdown 幻灯片</string>
			<key>CFBundleTypeRole</key><string>Viewer</string>
			<key>LSHandlerRank</key><string>Alternate</string>
			<key>LSItemContentTypes</key>
			<array>
				<string>net.daringfireball.markdown</string>
				<string>public.plain-text</string>
			</array>
		</dict>
		<dict>
			<key>CFBundleTypeName</key><string>PDF 演示</string>
			<key>CFBundleTypeRole</key><string>Viewer</string>
			<key>LSHandlerRank</key><string>Alternate</string>
			<key>LSItemContentTypes</key>
			<array>
				<string>com.adobe.pdf</string>
			</array>
		</dict>
	</array>
</dict>
</plist>
PLIST

echo "==> ad-hoc sign"
codesign --force --sign - "$APP"

if [ -n "${OPEN_APP:-}" ]; then
  echo "==> launch"
  open "$APP"
fi

echo "==> copy to $DEST"
mkdir -p "$DEST"
rm -rf "$DEST/Slidrama.app"
cp -R "$APP" "$DEST/Slidrama.app"
codesign --force --sign - "$DEST/Slidrama.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST/Slidrama.app" >/dev/null 2>&1 || true
echo "OK: $DEST/Slidrama.app ($ARCH)"
