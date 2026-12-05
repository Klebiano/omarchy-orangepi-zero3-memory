#!/usr/bin/env bash
# Reverts Omarchy Orange Pi Zero 3 memory optimizations.
# Run as regular user to revert user-level changes, or with sudo to revert system-level changes too.
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
  echo "==> Reverting system-level optimizations"
  systemctl disable --now omarchy-mem-reclaim.service 2>/dev/null || true
  rm -f /etc/systemd/system/omarchy-mem-reclaim.service
  rm -f /usr/local/sbin/omarchy-mem-reclaim-root.sh
  rm -f /etc/sysctl.d/99-orangepi-zero3-memory.conf
  rm -f /etc/udev/rules.d/60-orangepi-zero3-io.rules
  rm -f /etc/tmpfiles.d/99-orangepi-zero3-perf.conf
  rm -f /etc/systemd/zram-generator.conf.d/99-orangepi-zero3-zram.conf
  rm -f /etc/systemd/journald.conf.d/20-orangepi-zero3-journald.conf
  udevadm control --reload-rules >/dev/null 2>&1 || true
  systemctl daemon-reload
  sysctl --system >/dev/null 2>&1 || true
  systemctl restart systemd-journald 2>/dev/null || true

  for svc in upower.service power-profiles-daemon.service avahi-daemon.socket avahi-daemon.service; do
    systemctl enable --now "$svc" 2>/dev/null || true
  done
  echo "==> System-level optimizations reverted."
  exit 0
fi

echo "==> Reverting user-level optimizations"
systemctl --user disable --now omarchy-mem-cleaner.service omarchy-startup-optimize.service 2>/dev/null || true
rm -f "$HOME/.config/systemd/user/omarchy-mem-cleaner.service"
rm -f "$HOME/.config/systemd/user/omarchy-startup-optimize.service"
rm -f "$HOME/.local/bin/omarchy-mem-cleaner.sh"
rm -f "$HOME/.local/bin/omarchy-startup-optimize.sh"

USER_SERVICES_TO_UNMASK=(
  superwhisper.service
  omarchy-fcitx5.service
  owed.service
  gvfs-daemon.service
  gvfs-metadata.service
  at-spi-dbus-bus.service
  xdg-document-portal.service
)

for svc in "${USER_SERVICES_TO_UNMASK[@]}"; do
  systemctl --user unmask "$svc" 2>/dev/null || true
done

for svc in superwhisper.service omarchy-fcitx5.service owed.service; do
  systemctl --user enable --now "$svc" 2>/dev/null || true
done

rm -f "$HOME/.config/hypr/orangepi-zero3-lowmem.lua"
if [[ -f "$HOME/.config/hypr/looknfeel.lua" ]]; then
  sed -i '/orangepi-zero3-lowmem/d; /Orange Pi Zero 3 low-memory overrides/d' "$HOME/.config/hypr/looknfeel.lua"
fi

# Revert optional YouTube H.264 injection & Cedrus VA-API user config
EXT_DIR="$HOME/.local/share/omarchy-orangepi-zero3/youtube-h264"
rm -rf "$HOME/.local/share/omarchy-orangepi-zero3"
rm -f "$HOME/.config/uwsm/env.d/cedrus-vaapi.conf"
for flags_file in "$HOME/.config/chrome-flags.conf" "$HOME/.config/chromium-flags.conf"; do
  if [[ -f "$flags_file" ]]; then
    sed -i "s|,${EXT_DIR}||g; s|^--load-extension=${EXT_DIR}$||g" "$flags_file"
    sed -i 's|,VaapiIgnoreDriverChecks||g' "$flags_file"
    sed -i '/^--use-gl=angle$/d; /^--use-angle=gles-egl$/d; /^$/d' "$flags_file"
  fi
done
for base in "$HOME/.config/mozilla/firefox" "$HOME/.mozilla/firefox"; do
  [[ -d "$base" ]] || continue
  for user_js in "$base"/*/user.js; do
    [[ -f "$user_js" ]] || continue
    sed -i '\|^// BEGIN omarchy-orangepi-zero3-video$|,\|^// END omarchy-orangepi-zero3-video$|d' "$user_js"
  done
done

systemctl --user daemon-reload
echo "==> User-level optimizations reverted."
