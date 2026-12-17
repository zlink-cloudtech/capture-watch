#!/usr/bin/env bash
set -euo pipefail
launchctl bootout "gui/$(id -u)/local.capturewatch" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/local.capturewatch.plist"
rm -rf "$HOME/Applications/CaptureWatch.app"
rm -rf "$HOME/Library/Application Support/CaptureWatch"
echo "Removed app, LaunchAgent and config."
echo "Event log kept at ~/Library/Logs/CaptureWatch (delete manually if not needed)."
