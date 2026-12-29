#!/bin/sh
# Build Sesle.app, linking the static tinyasr library.
#   MODELS="tr-az en-es-it-pt"  model packs from tinyasr/models to bundle
#   TINYASR=/path/to/tinyasr    use an existing checkout instead of the pinned one
#   FULL=1                      unsandboxed app that pastes by itself (needs a much wider permission)
set -eu

ROOT="$(cd "$(dirname "$0")" && pwd)"
export MODELS="${MODELS:-tr-az en-es-it-pt}"
APP="$ROOT/build/Sesle.app"
RES="$APP/Contents/Resources"
PATH="$PATH:$HOME/.cargo/bin:/opt/homebrew/bin"

TINYASR="${TINYASR:-$("$ROOT/scripts/tinyasr.sh")}"
if [ ! -f "$TINYASR/target/release/libtinyasr.a" ]; then
  command -v cargo >/dev/null || { echo "Rust is needed to build tinyasr: brew install rust" >&2; exit 1; }
  (cd "$TINYASR" && MACOSX_DEPLOYMENT_TARGET=15.0 cargo build --release --features c-api)
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$RES/models" "$RES/sounds" "$RES/Licenses"

xcrun swiftc ${FULL:+-D FULL} -O -swift-version 5 -target arm64-apple-macosx15.0 \
  -import-objc-header "$ROOT/Sources/bridging.h" \
  -Xcc -I"$TINYASR/include" \
  -L "$TINYASR/target/release" -ltinyasr \
  -framework AppKit -framework AVFoundation -framework ApplicationServices -framework CoreGraphics -framework Carbon \
  -o "$APP/Contents/MacOS/Sesle" \
  "$ROOT"/Sources/*.swift

cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$ROOT/Resources/Mark.svg" "$RES/"
ditto "$ROOT/Resources/Integrations" "$RES/Integrations"
cp "$ROOT"/Resources/sounds/*.wav "$RES/sounds/"
cp "$ROOT/LICENSE" "$ROOT/THIRD_PARTY_NOTICES.md" "$ROOT"/LICENSES/* "$RES/Licenses/"

for pack in $MODELS; do
  gzip -dc "$TINYASR/models/$pack.tzf.gz" > "$RES/models/$pack.tzf"
done
gzip -dc "$TINYASR/models/silero_vad.onnx.gz" > "$RES/models/silero_vad.onnx"
gzip -dc "$TINYASR/models/tinypar.tpar.gz" > "$RES/models/tinypar.tpar"

IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk -F'"' '/"Apple Development: / {print $2; exit}')}"
if [ -z "$IDENTITY" ]; then
  echo "no signing identity; ad-hoc signing (macOS asks for permissions again after each rebuild)" >&2
  IDENTITY=-
fi
if [ -n "${FULL:-}" ]; then
  codesign --force --sign "$IDENTITY" --identifier dev.sesle.mac "$APP"
else
  codesign --force --options runtime --entitlements "$ROOT/Resources/Sesle.entitlements" --sign "$IDENTITY" --identifier dev.sesle.mac "$APP"
fi
echo "Built $APP (models: $MODELS)"
