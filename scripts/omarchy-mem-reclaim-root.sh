#!/usr/bin/env bash
# Root-level conditional kernel memory reclaim loop for Omarchy on Orange Pi Zero 3 (4 GiB RAM).
# Runs as a systemd system service. Only triggers drop_caches / compact_memory / journal vacuum
# when MemAvailable falls below THRESHOLD_MIB (default: 800 MiB).

set -euo pipefail

INTERVAL_SEC="${OMARCHY_RECLAIM_INTERVAL:-60}"
THRESHOLD_MIB="${OMARCHY_RECLAIM_THRESHOLD_MIB:-800}"
COOLDOWN_SEC="${OMARCHY_RECLAIM_COOLDOWN:-300}"
LAST_CLEAN=0

log() {
  printf '[omarchy-mem-reclaim] %s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

mem_available_mib() {
  awk '/^MemAvailable:/ { printf "%d", $2 / 1024 }' /proc/meminfo
}

reclaim_kernel_memory() {
  sync
  # Reclaim pagecache, dentries, and inodes
  echo 3 > /proc/sys/vm/drop_caches
  # Compact fragmented memory pages if supported by the kernel
  if [[ -w /proc/sys/vm/compact_memory ]]; then
    echo 1 > /proc/sys/vm/compact_memory || true
  fi
  # Keep journald memory/disk footprint bounded
  journalctl --vacuum-size=16M >/dev/null 2>&1 || true
}

log "Started (interval=${INTERVAL_SEC}s, threshold=${THRESHOLD_MIB}MiB, cooldown=${COOLDOWN_SEC}s)"

while true; do
  avail=$(mem_available_mib)
  now=$(date +%s)

  if (( avail < THRESHOLD_MIB )) && (( now - LAST_CLEAN >= COOLDOWN_SEC )); then
    log "MemAvailable=${avail}MiB < ${THRESHOLD_MIB}MiB — reclaiming kernel caches"
    reclaim_kernel_memory
    LAST_CLEAN=$now
    after=$(mem_available_mib)
    log "Reclaim done: MemAvailable ${avail}MiB -> ${after}MiB"
  fi

  sleep "$INTERVAL_SEC"
done
