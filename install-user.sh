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

configure_chromium_flags() {
  local flags_file="$1"
  local ext_dir="$2"

  [[ -f "$flags_file" ]] || touch "$flags_file"

  # Append youtube-h264 to existing --load-extension=... line (preserving Omarchy defaults)
  if grep -q '^--load-extension=' "$flags_file"; then
    if ! grep -Fq "$ext_dir" "$flags_file"; then
      sed -i "s|^--load-extension=.*|&,${ext_dir}|" "$flags_file"
    fi
  else
    printf -- '--load-extension=%s\n' "$ext_dir" >> "$flags_file"
  fi

  # Append VaapiIgnoreDriverChecks to existing --enable-features=... line
  if grep -q '^--enable-features=' "$flags_file"; then
    if ! grep -Fq 'VaapiIgnoreDriverChecks' "$flags_file"; then
      sed -i 's|^--enable-features=.*|&,VaapiIgnoreDriverChecks|' "$flags_file"
    fi
  else
    printf -- '--enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoDecodeLinuxZeroCopyGL,VaapiIgnoreDriverChecks\n' >> "$flags_file"
  fi

  # Ensure ANGLE GLES/EGL backend for Mali-G31 (Panfrost)
  grep -Fqx -- '--use-gl=angle' "$flags_file" || printf -- '--use-gl=angle\n' >> "$flags_file"
  grep -Fqx -- '--use-angle=gles-egl' "$flags_file" || printf -- '--use-angle=gles-egl\n' >> "$flags_file"
}

configure_firefox_prefs() {
  local src_js="$REPO_DIR/firefox/user-h264-vaapi.js"
  local marker_begin="// BEGIN omarchy-orangepi-zero3-video"
  local marker_end="// END omarchy-orangepi-zero3-video"
  local profile_dir

  for base in "$HOME/.config/mozilla/firefox" "$HOME/.mozilla/firefox"; do
    [[ -d "$base" ]] || continue
    for profile_dir in "$base"/*.default* "$base"/*default-release*; do
      [[ -d "$profile_dir" ]] || continue
      local user_js="$profile_dir/user.js"
      [[ -f "$user_js" ]] || touch "$user_js"
      # Remove previous managed block if present
      sed -i "\|^${marker_begin}\$|,\|^${marker_end}\$|d" "$user_js"
      {
        printf '\n%s\n' "$marker_begin"
        cat "$src_js"
        printf '%s\n' "$marker_end"
      } >> "$user_js"
    done
  done
}

install_optional_video_hwaccel() {
  local ext_dest="$HOME/.local/share/omarchy-orangepi-zero3/youtube-h264"

  echo "==> Installing local YouTube Force-H.264 extension to $ext_dest"
  install -d -m 0755 "$ext_dest"
  install -m 0644 "$REPO_DIR/chromium/extensions/youtube-h264/manifest.json" "$ext_dest/manifest.json"
  install -m 0644 "$REPO_DIR/chromium/extensions/youtube-h264/force-h264.js" "$ext_dest/force-h264.js"

  echo "==> Updating Chromium/Chrome flags (preserving Omarchy defaults)"
  configure_chromium_flags "$HOME/.config/chrome-flags.conf" "$ext_dest"
  configure_chromium_flags "$HOME/.config/chromium-flags.conf" "$ext_dest"

  echo "==> Updating Firefox profile user.js (force H.264 + VA-API)"
  configure_firefox_prefs

  echo "==> Installing Cedrus VA-API environment variables in ~/.config/uwsm/env.d/"
  install -d -m 0755 "$HOME/.config/uwsm/env.d"
  install -m 0644 "$REPO_DIR/uwsm/cedrus-vaapi.conf" "$HOME/.config/uwsm/env.d/cedrus-vaapi.conf"

  echo "==> Installing VA-API V4L2-request driver"
  if pacman -Si libva-v4l2_request-avd >/dev/null 2>&1; then
    echo "==> Found official Omarchy package 'libva-v4l2_request-avd' (pre-compiled, signed — no AUR needed)"
    sudo pacman -S --needed libva-v4l2_request-avd
  else
    echo ""
    echo "SECURITY WARNING: The Arch User Repository (AUR) is community-maintained"
    echo "and unverified. Malicious or compromised AUR packages can execute arbitrary"
    echo "code during build/installation. Always inspect the PKGBUILD before installing."
    read -r -p "Install 'libva-v4l2-request' (v1.3) from the AUR? [y/N]: " aur_ans
    case "${aur_ans:-N}" in
      [yY]|[yY][eE][sS])
        if command -v yay >/dev/null 2>&1; then
          yay -S --needed libva-v4l2-request
        elif command -v paru >/dev/null 2>&1; then
          paru -S --needed libva-v4l2-request
        else
          echo "Neither 'yay' nor 'paru' was found. Please install 'libva-v4l2-request' manually." >&2
        fi
        ;;
      *)
        echo "==> Skipping AUR driver installation (YouTube H.264 JS injection & Chromium flags are still active)."
        ;;
    esac
  fi
}

echo ""
echo "------------------------------------------------------------------------"
echo "Optional: YouTube H.264 Injection + Allwinner Cedrus VA-API (AUR)"
echo "------------------------------------------------------------------------"
echo "Why: On Orange Pi Zero 3 (Allwinner H618), the Mali-G31 GPU does not"
echo "decode video. Hardware decoding is handled by the Cedrus VPU (/dev/video0),"
echo "which supports H.264/HEVC/VP8/MPEG-2 (not YouTube's default AV1/VP9)."
echo "Enabling this option will:"
echo "  1. Inject a small local JS extension (~/.local/share/omarchy-orangepi-zero3/youtube-h264)"
echo "     via --load-extension to force YouTube to serve H.264 instead of AV1/VP9."
echo "  2. Update ~/.config/chrome-flags.conf and ~/.config/chromium-flags.conf"
echo "     with Mali-G31 ANGLE/GLES and VA-API flags."
echo "  3. Set LIBVA_DRIVER_NAME=v4l2_request in ~/.config/uwsm/env.d/."
echo "  4. Install the VA-API V4L2-request driver: prefers the official signed"
echo "     Omarchy package 'libva-v4l2_request-avd' (no AUR needed), or optionally"
echo "     falls back to 'libva-v4l2-request' (v1.3) from the AUR."
echo ""
echo "SECURITY WARNING (if using AUR fallback): The Arch User Repository (AUR) is"
echo "community-maintained and unverified. Malicious or compromised AUR packages can"
echo "execute arbitrary code during build/installation. Always inspect the PKGBUILD."
echo "------------------------------------------------------------------------"

if [[ -t 0 ]]; then
  read -r -p "Install YouTube H.264 injection, Chromium flags, and Cedrus VA-API driver? [y/N]: " ans
  case "${ans:-N}" in
    [yY]|[yY][eE][sS])
      install_optional_video_hwaccel
      ;;
    *)
      echo "==> Skipping optional YouTube H.264 / AUR video hardware acceleration."
      ;;
  esac
else
  echo "==> Non-interactive shell detected; skipping optional AUR video acceleration prompt."
fi

echo "==> User-level optimizations applied successfully!"
