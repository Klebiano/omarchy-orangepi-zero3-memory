#!/usr/bin/env bash
# User-level installer for Omarchy on Orange Pi Zero 3 (no sudo required).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "==> Installing user scripts to ~/.local/bin"
install -d -m 0755 "$HOME/.local/bin"
install -m 0755 "$REPO_DIR/scripts/omarchy-mem-cleaner.sh" "$HOME/.local/bin/omarchy-mem-cleaner.sh"
install -m 0755 "$REPO_DIR/scripts/omarchy-startup-optimize.sh" "$HOME/.local/bin/omarchy-startup-optimize.sh"

echo "==> Installing user systemd units to ~/.config/systemd/user"
install -d -m 0755 "$HOME/.config/systemd/user"
install -m 0644 "$REPO_DIR/systemd/user/omarchy-mem-cleaner.service" "$HOME/.config/systemd/user/omarchy-mem-cleaner.service"
install -m 0644 "$REPO_DIR/systemd/user/omarchy-startup-optimize.service" "$HOME/.config/systemd/user/omarchy-startup-optimize.service"

echo "==> Disabling and masking heavy optional user services"
USER_SERVICES_TO_MASK=(
  superwhisper.service
  omarchy-fcitx5.service
  owed.service
  gvfs-daemon.service
  gvfs-metadata.service
  at-spi-dbus-bus.service
  xdg-document-portal.service
)

for svc in "${USER_SERVICES_TO_MASK[@]}"; do
  systemctl --user stop "$svc" 2>/dev/null || true
  systemctl --user disable "$svc" 2>/dev/null || true
  systemctl --user mask "$svc" 2>/dev/null || true
done

echo "==> Installing Hyprland low-memory overrides in ~/.config/hypr/"
install -d -m 0755 "$HOME/.config/hypr"
install -m 0644 "$REPO_DIR/hypr/orangepi-zero3-lowmem.lua" "$HOME/.config/hypr/orangepi-zero3-lowmem.lua"

LOOKNFEEL="$HOME/.config/hypr/looknfeel.lua"
REQUIRE_LINE='require("hypr.orangepi-zero3-lowmem")'
if [[ ! -f "$LOOKNFEEL" ]] || ! grep -Fq "$REQUIRE_LINE" "$LOOKNFEEL"; then
  printf '\n-- Orange Pi Zero 3 low-memory overrides\n%s\n' "$REQUIRE_LINE" >> "$LOOKNFEEL"
fi

echo "==> Reloading user systemd and enabling startup services"
systemctl --user daemon-reload
systemctl --user enable --now omarchy-startup-optimize.service
systemctl --user enable --now omarchy-mem-cleaner.service

# Reload Hyprland if an instance is active
if [[ -d "/run/user/$(id -u)/hypr" ]]; then
  HIS="$(ls -1 "/run/user/$(id -u)/hypr" 2>/dev/null | head -n 1 || true)"
  if [[ -n "$HIS" ]]; then
    HYPRLAND_INSTANCE_SIGNATURE="$HIS" hyprctl reload >/dev/null 2>&1 || true
  fi
fi

echo "==> User-level optimizations applied successfully!"
