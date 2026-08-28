#!/usr/bin/env bash
# Install ROG Hub services, AniMe Matrix assets, and system reliability helpers
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_DIR="$(dirname "$SCRIPT_DIR")"
ASSETS_DIR="$PLUGIN_DIR/assets/anime-matrix"
SERVICE_DIR="$HOME/.config/systemd/user"
SHARE_DIR="$HOME/.local/share/omarchy/anime-matrix"

echo "=========================================="
echo "  ASUS ROG Hub — Service & Asset Installer"
echo "=========================================="
echo ""

echo "==> [1/3] Installing systemd user services..."
mkdir -p "$SERVICE_DIR"
cp "$SCRIPT_DIR/omarchy-anime-matrix.service" "$SERVICE_DIR/"
cp "$SCRIPT_DIR/omarchy-anime-matrix-static.service" "$SERVICE_DIR/"
cp "$SCRIPT_DIR/omarchy-anime-matrix-animated.service" "$SERVICE_DIR/"

echo "==> [2/3] Installing AniMe Matrix artwork & animations..."
mkdir -p "$SHARE_DIR"
if [[ -d "$ASSETS_DIR" ]]; then
  cp "$ASSETS_DIR"/* "$SHARE_DIR/" 2>/dev/null || true
  echo "    Installed $(ls -1 "$SHARE_DIR" | wc -l) assets to $SHARE_DIR"
fi

echo "==> [3/3] Enabling background services..."
systemctl --user daemon-reload
systemctl --user enable --now omarchy-anime-matrix.service

echo ""
echo "=========================================="
echo "  ✅ User installation complete!"
echo "=========================================="
echo ""
echo "Optional Hardware Stability Helpers (Requires sudo):"
echo "  1. To auto-recover asusd connection after sleep/suspend:"
echo "     sudo cp \"$SCRIPT_DIR/asusd-resume.sh\" /usr/lib/systemd/system-sleep/"
echo ""
echo "  2. To prevent USB autosuspend on AniMe Matrix controller:"
echo "     sudo cp \"$SCRIPT_DIR/99-asus-anime-usb.rules\" /etc/udev/rules.d/"
echo ""
echo "  3. To allow CPU Boost toggle without root prompts:"
echo "     sudo cp \"$SCRIPT_DIR/99-cpu-boost.rules\" /etc/udev/rules.d/"
echo "     sudo udevadm control --reload-rules && sudo udevadm trigger"
echo ""
