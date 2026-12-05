#!/usr/bin/env bash
# System-level installer for Omarchy on Orange Pi Zero 3 (requires sudo/root).
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Please run with sudo: sudo $0" >&2
  exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "==> Installing sysctl VM tuning"
install -d -m 0755 /etc/sysctl.d
install -m 0644 "$REPO_DIR/sysctl/99-orangepi-zero3-memory.conf" /etc/sysctl.d/99-orangepi-zero3-memory.conf
sysctl --system >/dev/null

echo "==> Installing ZRAM zstd configuration"
install -d -m 0755 /etc/systemd/zram-generator.conf.d
install -m 0644 "$REPO_DIR/systemd/system/99-orangepi-zero3-zram.conf" /etc/systemd/zram-generator.conf.d/99-orangepi-zero3-zram.conf

echo "==> Installing journald memory cap"
install -d -m 0755 /etc/systemd/journald.conf.d
install -m 0644 "$REPO_DIR/systemd/system/20-orangepi-zero3-journald.conf" /etc/systemd/journald.conf.d/20-orangepi-zero3-journald.conf
systemctl restart systemd-journald || true
journalctl --vacuum-size=16M >/dev/null 2>&1 || true

echo "==> Disabling unnecessary system services on Orange Pi Zero 3"
SYSTEM_SERVICES_TO_DISABLE=(
  upower.service
  power-profiles-daemon.service
  avahi-daemon.service
  avahi-daemon.socket
)

for svc in "${SYSTEM_SERVICES_TO_DISABLE[@]}"; do
  systemctl stop "$svc" 2>/dev/null || true
  systemctl disable "$svc" 2>/dev/null || true
done

echo "==> Installing conditional root kernel memory reclaim loop"
install -d -m 0755 /usr/local/sbin
install -m 0755 "$REPO_DIR/scripts/omarchy-mem-reclaim-root.sh" /usr/local/sbin/omarchy-mem-reclaim-root.sh
install -m 0644 "$REPO_DIR/systemd/system/omarchy-mem-reclaim.service" /etc/systemd/system/omarchy-mem-reclaim.service
systemctl daemon-reload
systemctl enable --now omarchy-mem-reclaim.service

echo "==> System-level optimizations applied! (Reboot to activate zram zstd if currently on lzo-rle.)"
