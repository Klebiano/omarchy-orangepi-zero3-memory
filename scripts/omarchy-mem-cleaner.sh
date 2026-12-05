#!/usr/bin/env bash
# Intelligent conditional memory cleanup loop for Omarchy on Orange Pi Zero 3 (4 GiB RAM).
# Runs as a systemd user service at startup. Only cleans caches when MemAvailable drops
# below THRESHOLD_MIB (default: 900 MiB) to avoid unnecessary SD/eMMC wear.

set -euo pipefail

INTERVAL_SEC="${OMARCHY_MEM_INTERVAL:-60}"
THRESHOLD_MIB="${OMARCHY_MEM_THRESHOLD_MIB:-900}"
COOLDOWN_SEC="${OMARCHY_MEM_COOLDOWN:-180}"
LAST_CLEAN=0

log() {
  printf '[omarchy-mem-cleaner] %s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

mem_available_mib() {
  awk '/^MemAvailable:/ { printf "%d", $2 / 1024 }' /proc/meminfo
}

cleanup_user_caches() {
  # Remove stale thumbnails older than 3 days
  if [[ -d "$HOME/.cache/thumbnails" ]]; then
    find "$HOME/.cache/thumbnails" -type f -mtime +3 -delete 2>/dev/null || true
  fi

  # Remove stale user temp files in /tmp older than 6 hours (only owned by current user)
  find /tmp -maxdepth 2 -user "$USER" -type f -mmin +360 \
    ! -name '*.lock' ! -name '*.sock' -delete 2>/dev/null || true

  # Trim Mesa shader cache if it grows beyond 128 MiB
  if [[ -d "$HOME/.cache/mesa_shader_cache" ]]; then
    local mesa_kb
    mesa_kb=$(du -sk "$HOME/.cache/mesa_shader_cache" 2>/dev/null | awk '{print $1}')
    if [[ "${mesa_kb:-0}" -gt 131072 ]]; then
      find "$HOME/.cache/mesa_shader_cache" -type f -mtime +7 -delete 2>/dev/null || true
    fi
  fi
}

log "Started (interval=${INTERVAL_SEC}s, threshold=${THRESHOLD_MIB}MiB, cooldown=${COOLDOWN_SEC}s)"

while true; do
  avail=$(mem_available_mib)
  now=$(date +%s)

  if (( avail < THRESHOLD_MIB )) && (( now - LAST_CLEAN >= COOLDOWN_SEC )); then
    log "MemAvailable=${avail}MiB < ${THRESHOLD_MIB}MiB — running user cache cleanup"
    cleanup_user_caches
    LAST_CLEAN=$now
    after=$(mem_available_mib)
    log "Cleanup done: MemAvailable ${avail}MiB -> ${after}MiB"
  fi

  sleep "$INTERVAL_SEC"
done
