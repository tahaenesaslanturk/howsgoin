#!/bin/bash
# Mac sürüm dosyalarını üretir: evrensel + Apple Silicon + Intel (zip).
# İmza: SIGN_IDENTITY verilmezse ilk "Developer ID Application" sertifikası, o da yoksa build.sh'nin varsayılanı.
set -euo pipefail
cd "$(dirname "$0")"
OUT=dist # build.sh her seferinde build/ klasörünü temizler
mkdir -p "$OUT"
export SIGN_IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | awk '/Developer ID Application/ {print $2; exit}')}"
[[ -z "$SIGN_IDENTITY" ]] && unset SIGN_IDENTITY

for variant in "Universal:arm64 x86_64" "AppleSilicon:arm64" "Intel:x86_64"; do
  name="${variant%%:*}"; archs="${variant#*:}"
  ARCHS="$archs" ./build.sh > /dev/null
  file="HowsGoin-macOS-$name.zip"
  [[ "$name" == "Universal" ]] && file="HowsGoin-macOS.zip"
  rm -f "$OUT/$file"
  ditto -c -k --sequesterRsrc --keepParent build/HowsGoin.app "$OUT/$file"
  echo "✓ $OUT/$file ($(lipo -archs build/HowsGoin.app/Contents/MacOS/HowsGoin))"
done
