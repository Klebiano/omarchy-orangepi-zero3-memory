#!/usr/bin/env bash
# Startup optimization script for Omarchy on Orange Pi Zero 3 (4 GiB RAM).
# Ensures heavy optional user daemons remain stopped when the graphical session starts.

set -euo pipefail

OPTIONAL_USER_UNITS=(
  superwhisper.service
  omarchy-fcitx5.service
  owed.service
  gvfs-daemon.service
  gvfs-metadata.service
  at-spi-dbus-bus.service
  xdg-document-portal.service
)

for unit in "${OPTIONAL_USER_UNITS[@]}"; do
  if systemctl --user is-active --quiet "$unit" 2>/dev/null; then
    systemctl --user stop "$unit" 2>/dev/null || true
  fi
done

# Ensure leftover Superwhisper helper processes (indicator / cloud workers) are not lingering
pkill -x superwhisper-indicator 2>/dev/null || true
pkill -x superwhisper 2>/dev/null || true
