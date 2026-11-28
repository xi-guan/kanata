#!/usr/bin/env bash
set -euo pipefail

INSTALL_DIR="/Library/Application Support/kanata"
BINARY="$INSTALL_DIR/kanata"
PLIST_DST="/Library/LaunchDaemons/com.kanata.daemon.plist"
SERVICE="com.kanata.daemon"
CONFIG_DIR="$HOME/.config/kanata"

echo "==> stopping service..."
sudo launchctl unload "$PLIST_DST" 2>/dev/null || true

echo "==> removing launchd plist"
sudo rm -f "$PLIST_DST"

echo "==> removing binary"
sudo rm -f "$BINARY"
sudo rmdir "$INSTALL_DIR" 2>/dev/null || true

echo "==> removing config"
rm -rf "$CONFIG_DIR"

echo "==> done. kanata has been uninstalled."
