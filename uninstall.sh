#!/bin/bash
# WhatsLock'u kaldırır. Şifre kaydını da silmek için: ./uninstall.sh --purge
set -uo pipefail

LABEL="com.whatslock.app"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
pkill -x WhatsLock 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
rm -rf "$HOME/Applications/WhatsLock.app"

if [[ "${1:-}" == "--purge" ]]; then
  security delete-generic-password -s "$LABEL" -a master-password >/dev/null 2>&1
  defaults delete "$LABEL" 2>/dev/null
  echo "✓ Şifre kaydı ve ayarlar silindi"
fi
echo "✓ WhatsLock kaldırıldı"
