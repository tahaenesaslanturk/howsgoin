#!/bin/bash
# HowsGoin.app'i derler (Apple Silicon + Intel evrensel ikili) ve imzalar.
# Simgeyi yeniden üretmek için: swift tools/make-icon.swift Resources
set -euo pipefail
cd "$(dirname "$0")"

APP="build/HowsGoin.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

FLAGS=(-O -swift-version 5 -module-name HowsGoin ${SWIFT_FLAGS:-})
# Mimariler: varsayılan evrensel (Apple Silicon + Intel). Tek mimari için: ARCHS="arm64" ya da ARCHS="x86_64"
ARCHS="${ARCHS:-arm64 x86_64}"
SLICES=()
for arch in $ARCHS; do
  echo "→ $arch derleniyor…"
  swiftc "${FLAGS[@]}" -target "$arch-apple-macos13.0" -o "build/HowsGoin-$arch" Sources/*.swift
  SLICES+=("build/HowsGoin-$arch")
done
lipo -create -output "$APP/Contents/MacOS/HowsGoin" "${SLICES[@]}"
rm "${SLICES[@]}"

cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp shared/web/bootstrap.js shared/web/selectors.json "$APP/Contents/Resources/"

# İmza: SIGN_IDENTITY verilmişse onu, yoksa ilk "Apple Development" sertifikasını, o da yoksa ad-hoc kullan.
# Sabit bir sertifikayla imzalamak, her yeniden derlemede Anahtar Zinciri izni sorulmasını önler.
IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ {print $2; exit}')}"
IDENTITY="${IDENTITY:--}"
codesign --force --sign "$IDENTITY" --options runtime --entitlements HowsGoin.entitlements "$APP"
[[ "$IDENTITY" == "-" ]] && echo "ℹ︎ Ad-hoc imzalandı (yeniden kurulumda Anahtar Zinciri izni sorulabilir)"
echo "✓ $APP hazır"
