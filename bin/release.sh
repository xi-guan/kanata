#!/usr/bin/env bash
set -euo pipefail

# root-owned so nothing running as your user can swap what the root daemon runs
INSTALL_DIR="/Library/Application Support/kanata"
BINARY="$INSTALL_DIR/kanata"
KANATA_PLIST_SRC="$HOME/.config/kanata/com.kanata.daemon.plist"
KANATA_PLIST_DST="/Library/LaunchDaemons/com.kanata.daemon.plist"
KANATA_SERVICE="com.kanata.daemon"

VHID_PLIST_SRC="$HOME/.config/kanata/org.pqrs.service.daemon.Karabiner-VirtualHIDDevice-Daemon.plist"
VHID_PLIST_DST="/Library/LaunchDaemons/org.pqrs.service.daemon.Karabiner-VirtualHIDDevice-Daemon.plist"
VHID_SERVICE="org.pqrs.service.daemon.Karabiner-VirtualHIDDevice-Daemon"

# the sources sit in user-writable ~/.config, so review a root-owned copy before root installs it
review_plist() {
    local src="$1" dst="$2" staged="$INSTALL_DIR/${2##*/}"
    sudo install -o root -g wheel -m 644 "$src" "$staged"
    if cmp -s "$staged" "$dst"; then
        return
    fi
    echo "==> $dst 要改了, 以 - 开头的行会被去掉, 以 + 开头的行是新内容:"
    diff -uN "$dst" "$staged" || true
    read -r -p "    确认安装? 输入 y 回车才装 [y/N] " answer
    if [[ "$answer" != [yY] ]]; then
        sudo rm -f "$staged"
        echo "    已取消, 什么都没装, kanata 照常运行"
        exit 1
    fi
}

install_plist() {
    sudo mv "$INSTALL_DIR/${1##*/}" "$1"
}

echo "==> building release..."
cargo build --release

sudo install -d -o root -g wheel -m 755 "$INSTALL_DIR"
vhid_running=false
if sudo launchctl list | grep -q "$VHID_SERVICE"; then
    vhid_running=true
fi
review_plist "$KANATA_PLIST_SRC" "$KANATA_PLIST_DST"
if ! $vhid_running; then
    review_plist "$VHID_PLIST_SRC" "$VHID_PLIST_DST"
fi

echo "==> stopping kanata service..."
sudo launchctl unload "$KANATA_PLIST_DST" 2>/dev/null || true

echo "==> installing binary to $BINARY"
sudo install -o root -g wheel -m 755 target/release/kanata "$BINARY"
sudo codesign --force --sign "kanata-signing" "$BINARY"

echo "==> installing vhid daemon plist"
if ! $vhid_running; then
    install_plist "$VHID_PLIST_DST"
    sudo launchctl load "$VHID_PLIST_DST"
    echo "    started $VHID_SERVICE"
else
    echo "    $VHID_SERVICE already running"
fi

echo "==> installing kanata plist"
install_plist "$KANATA_PLIST_DST"

echo "==> starting kanata service..."
sudo launchctl load "$KANATA_PLIST_DST"

echo "==> done. check status:"
sudo launchctl list | grep -E "$KANATA_SERVICE|$VHID_SERVICE" || echo "service not found"
