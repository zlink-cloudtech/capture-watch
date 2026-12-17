#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/scripts/build-app.sh"
DEST="$HOME/Applications/CaptureWatch.app"
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
launchctl bootout "gui/$(id -u)/local.capturewatch" 2>/dev/null || true
rm -rf "${DEST:?}"
cp -R "$ROOT/build/CaptureWatch.app" "$DEST"
PLIST="$HOME/Library/LaunchAgents/local.capturewatch.plist"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>local.capturewatch</string>
    <key>ProgramArguments</key><array><string>$DEST/Contents/MacOS/CaptureWatch</string></array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
    <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
EOF
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "Installed and started. Logs: ~/Library/Logs/CaptureWatch/events.jsonl"
