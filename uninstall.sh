#!/bin/bash
# HowsGoin'u kaldırır. Şifre kaydını ve ayarları da silmek için: ./uninstall.sh --purge
set -uo pipefail

LABEL="com.howsgoin.app"
DATA_ID="com.whatslock.app" # paket kimliği / anahtar zinciri servisi (geriye uyumluluk için değişmedi)
for l in "$LABEL" "com.whatslock.app"; do
  launchctl bootout "gui/$(id -u)/$l" 2>/dev/null
  rm -f "$HOME/Library/LaunchAgents/$l.plist"
done
pkill -x HowsGoin 2>/dev/null
pkill -x WhatsLock 2>/dev/null
rm -rf "/Applications/HowsGoin.app" "$HOME/Applications/HowsGoin.app" "$HOME/Applications/WhatsLock.app"

if [[ "${1:-}" == "--purge" ]]; then
  security delete-generic-password -s "$DATA_ID" -a master-password >/dev/null 2>&1
  defaults delete "$DATA_ID" 2>/dev/null
  echo "✓ Şifre kaydı ve ayarlar silindi"
fi
echo "✓ HowsGoin kaldırıldı"
