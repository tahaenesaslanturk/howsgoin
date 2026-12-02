#!/bin/bash
# HowsGoin'u derler, /Applications'a (Uygulamalar) kurar ve oturum açılışında başlatan
# (zorla kapatılırsa yeniden açan) bir LaunchAgent ekler.
set -euo pipefail
cd "$(dirname "$0")"

LABEL="com.howsgoin.app"
DEST="/Applications/HowsGoin.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

./build.sh

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
pkill -x HowsGoin 2>/dev/null || true

# Eski adla (WhatsLock) kurulmuş sürümü kaldır — şifre, ayarlar ve WhatsApp Web oturumu korunur
# (paket kimliği com.whatslock.app olarak kalır).
launchctl bootout "gui/$(id -u)/com.whatslock.app" 2>/dev/null || true
pkill -x WhatsLock 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/com.whatslock.app.plist"
rm -rf "$HOME/Applications/WhatsLock.app" "$HOME/Applications/HowsGoin.app" # eski kurulum yerleri

mkdir -p "$HOME/Library/LaunchAgents"
rm -rf "$DEST"
cp -R build/HowsGoin.app "$DEST"

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$LABEL</string>
	<key>ProgramArguments</key>
	<array>
		<string>$DEST/Contents/MacOS/HowsGoin</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<!-- Menüden (şifreyle) çıkılırsa kapalı kalır; zorla kapatılırsa/çökerse yeniden açılır. -->
	<key>KeepAlive</key>
	<dict>
		<key>SuccessfulExit</key>
		<false/>
	</dict>
	<key>ThrottleInterval</key>
	<integer>3</integer>
	<key>LimitLoadToSessionType</key>
	<string>Aqua</string>
	<key>ProcessType</key>
	<string>Interactive</string>
</dict>
</plist>
EOF

launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "✓ HowsGoin kuruldu: $DEST"
echo "  Menü çubuğundaki kilit simgesini kullanın. Kısayol: ⌃⌥⌘L"
