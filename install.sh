#!/bin/bash
# WhatsLock'u derler, ~/Applications'a kurar ve oturum açılışında başlatan
# (zorla kapatılırsa yeniden açan) bir LaunchAgent ekler.
set -euo pipefail
cd "$(dirname "$0")"

LABEL="com.whatslock.app"
DEST="$HOME/Applications/WhatsLock.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

./build.sh

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
pkill -x WhatsLock 2>/dev/null || true

mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$DEST"
cp -R build/WhatsLock.app "$DEST"

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$LABEL</string>
	<key>ProgramArguments</key>
	<array>
		<string>$DEST/Contents/MacOS/WhatsLock</string>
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
echo "✓ WhatsLock kuruldu: $DEST"
echo "  Menü çubuğundaki kilit simgesini kullanın. Kısayol: ⌃⌥⌘L"
