#!/bin/bash
# WhatsLock.app'i derler (Apple Silicon + Intel evrensel ikili) ve imzalar.
# Simgeyi yeniden üretmek için: swift tools/make-icon.swift Resources
set -euo pipefail
cd "$(dirname "$0")"

APP="build/WhatsLock.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

FLAGS=(-O -swift-version 5 -module-name WhatsLock ${SWIFT_FLAGS:-})
for arch in arm64 x86_64; do
  echo "→ $arch derleniyor…"
  swiftc "${FLAGS[@]}" -target "$arch-apple-macos13.0" -o "build/WhatsLock-$arch" Sources/*.swift
done
lipo -create -output "$APP/Contents/MacOS/WhatsLock" build/WhatsLock-arm64 build/WhatsLock-x86_64
rm build/WhatsLock-arm64 build/WhatsLock-x86_64

cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# İmza: SIGN_IDENTITY verilmişse onu, yoksa ilk "Apple Development" sertifikasını, o da yoksa ad-hoc kullan.
# Sabit bir sertifikayla imzalamak, her yeniden derlemede Anahtar Zinciri izni sorulmasını önler.
IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ {print $2; exit}')}"
IDENTITY="${IDENTITY:--}"
codesign --force --sign "$IDENTITY" --options runtime --entitlements WhatsLock.entitlements "$APP"
[[ "$IDENTITY" == "-" ]] && echo "ℹ︎ Ad-hoc imzalandı (yeniden kurulumda Anahtar Zinciri izni sorulabilir)"
echo "✓ $APP hazır"
