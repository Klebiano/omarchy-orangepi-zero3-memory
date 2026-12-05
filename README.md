# Omarchy Memory & Performance Optimization — Orange Pi Zero 3 (SBC)

Memory and SBC performance optimization scripts, `systemd` startup services, kernel/ZRAM/microSD tuning, and Hyprland overrides tailored for running **Omarchy Linux** smoothly on the **Orange Pi Zero 3 SBC** (Allwinner H618, 4x Cortex-A53, Mali-G31 GPU, 4 GiB RAM).

![Orange Pi Zero 3 Omarchy Demo](assets/orangepi-zero3-demo.gif)

> **Omarchy-safe:** No files in `/usr/share/omarchy/` are modified. All customizations live under `~/.config/`, `~/.local/bin/`, and `/etc/` drop-ins, staying fully compatible with `omarchy update`.

---

## Why this project exists

On an **Orange Pi Zero 3 (4 GiB RAM / ~3.8 GiB usable)** running off a microSD card, the default Omarchy desktop starts several background daemons designed for full desktops/laptops (Superwhisper voice dictation, XWayland, Fcitx5, GVFS, Flatpak document portal, AT-SPI accessibility, UPower, Power Profiles, and GPU-heavy compositor animations/blur/shadows), consuming **~1.6 GiB of RAM at idle** with no apps open.

This project cuts idle RAM usage (bringing available RAM up to **~2.5–2.6 GiB**), tunes CPU frequency scaling, microSD I/O, ZRAM, and the Mali-G31 Wayland compositor, and runs a **conditional memory cleanup loop** that only triggers when `MemAvailable` drops below a safe threshold — avoiding unnecessary microSD/eMMC wear.

---

## What is optimized

### 1. User-level optimizations (`install-user.sh` — no `sudo` required)
- **Disables and masks heavy optional user services at startup:**
  - `superwhisper.service` (daemon + indicator + cloud workers — ~230 MiB)
  - `omarchy-fcitx5.service` (~43 MiB)
  - `owed.service` (wallpaper engine daemon)
  - `gvfs-daemon.service` & `gvfs-metadata.service` (~45–50 MiB)
  - `at-spi-dbus-bus.service` (~25–30 MiB)
  - `xdg-document-portal.service` (~27 MiB)
- **Hyprland low-memory & GPU tuning (`hypr/orangepi-zero3-lowmem.lua`):**
  - Disables `animations`, `decoration.blur`, `decoration.shadow`, and `xwayland` via `~/.config/hypr/looknfeel.lua` (cuts compositor RAM and shared GPU `Shmem` buffers on Mali-G31).
  - Enables **`render:direct_scanout = 1`** and disables splash/logo rendering to reduce idle GPU/CPU overhead.
- **Startup `systemd --user` services:**
  - `omarchy-startup-optimize.service`: ensures optional daemons remain stopped when the graphical session starts.
  - `omarchy-mem-cleaner.service`: conditional cleanup loop checking `MemAvailable` every 60s; when it drops below `900 MiB` (180s cooldown), cleans safe user caches (`~/.cache/thumbnails`, stale `/tmp` files, and `mesa_shader_cache` > 128 MiB).

- **Optional YouTube H.264 injection + Cedrus VA-API (opt-in `[y/N]` prompt during `install-user.sh`):**
  - On the Allwinner H618, the Mali-G31 GPU handles 3D/compositing while video decoding is handled by the **Cedrus VPU** (`/dev/video0`, supporting H.264/HEVC/VP8/MPEG-2 — not YouTube's default AV1/VP9).
  - If you opt in (`y`), `install-user.sh` installs a tiny local unpacked extension (`chromium/extensions/youtube-h264/` — ~20 lines of vanilla JS injecting at `document_start` to force H.264 on YouTube without Chrome Web Store or `mpv`), appends it to `--load-extension=...` alongside Mali-G31/VA-API flags in `chrome-flags.conf` & `chromium-flags.conf`, adds native H.264 + VA-API preferences (`firefox/user-h264-vaapi.js`) to Firefox's `user.js`, sets `LIBVA_DRIVER_NAME=v4l2_request` via `~/.config/uwsm/env.d/cedrus-vaapi.conf`, and installs the VA-API V4L2-request driver — preferring the official signed Omarchy package **`libva-v4l2_request-avd`** (no AUR needed), with an optional fallback to **`libva-v4l2-request` (v1.3)** from the AUR.
  - > **AUR Security Warning:** If falling back to the AUR, note that the Arch User Repository is community-maintained and unverified; malicious or compromised AUR packages can execute arbitrary code during build/installation. This step is **disabled by default (`[y/N]`)** — always review the `PKGBUILD` before proceeding.

### 2. System-level SBC optimizations (`install-system.sh` — requires `sudo`)
- **CPU frequency governor (`tmpfiles/99-orangepi-zero3-perf.conf`):**
  - Switches from legacy `ondemand` to **`schedutil`**, hooking directly into the Linux scheduler for snappier frequency ramp-up to `1.416 GHz` on UI/app launches while dropping to `480 MHz` at idle.
- **Transparent Huge Pages (`tmpfiles/99-orangepi-zero3-perf.conf`):**
  - Sets `transparent_hugepage = never` to prevent THP compaction latency spikes and memory waste on 4 GiB ARM SBCs.
- **MicroSD / eMMC I/O tuning (`udev/60-orangepi-zero3-io.rules`):**
  - Sets `mq-deadline` I/O scheduler (lower CPU overhead than `kyber`/`bfq` on flash storage) and `read_ahead_kb = 256` for faster sequential app/library reads on `mmcblk*`.
- **Kernel VM & microSD writeback tuning (`sysctl/99-orangepi-zero3-memory.conf`):**
  - `vm.swappiness = 160`, `vm.vfs_cache_pressure = 150`, `vm.page-cluster = 0`, `vm.watermark_boost_factor = 0` (favors compressing cold pages into ZRAM and recycling VFS caches earlier).
  - `vm.dirty_writeback_centisecs = 1500` & `vm.dirty_expire_centisecs = 3000` (batches small microSD writes into larger flushes, cutting I/O stalls and flash wear).
- **ZRAM with `zstd` (`systemd/system/99-orangepi-zero3-zram.conf`):**
  - Configures `zram0` with `zram-size = ram` and `compression-algorithm = zstd` for higher compression ratio before touching disk swap.
- **Journald RAM cap (`systemd/system/20-orangepi-zero3-journald.conf`):**
  - `RuntimeMaxUse=16M` and `SystemMaxUse=50M`.
- **Disables laptop/mDNS services unnecessary on the SBC:**
  - `upower.service`, `power-profiles-daemon.service`, `avahi-daemon.service`, and `avahi-daemon.socket`.
- **Conditional kernel reclaim loop (`omarchy-mem-reclaim.service`):**
  - Monitors `MemAvailable` every 60s; when it drops below `800 MiB` (300s cooldown), runs `sync`, `echo 3 > /proc/sys/vm/drop_caches`, `compact_memory`, and `journalctl --vacuum-size=16M`.

### 3. Optional manual `/etc/fstab` microSD mount tweak
For even fewer microSD writes and better responsiveness, you can replace `rw,relatime` on your root `/` `ext4` mount in `/etc/fstab` with:
```text
rw,noatime,commit=60
```

---

## Repository structure

```text
├── assets/
│   └── orangepi-zero3-demo.gif            # Live demo: opening btop & fastfetch on Orange Pi Zero 3
├── chromium/
│   └── extensions/youtube-h264/           # Minimal local JS extension forcing H.264 on YouTube
├── firefox/
│   └── user-h264-vaapi.js                 # Native Firefox prefs forcing H.264 + VA-API
├── hypr/
│   └── orangepi-zero3-lowmem.lua          # Low-memory & direct-scanout Hyprland overrides
├── scripts/
│   ├── omarchy-mem-cleaner.sh             # Conditional user-space cleanup loop
│   ├── omarchy-mem-reclaim-root.sh        # Conditional kernel reclaim loop (root)
│   └── omarchy-startup-optimize.sh        # Session startup optimization script
├── sysctl/
│   └── 99-orangepi-zero3-memory.conf      # Kernel VM & microSD writeback parameters
├── tmpfiles/
│   └── 99-orangepi-zero3-perf.conf        # CPU schedutil governor & THP=never at boot
├── udev/
│   └── 60-orangepi-zero3-io.rules         # MicroSD mq-deadline scheduler & 256 KiB read-ahead
├── uwsm/
│   └── cedrus-vaapi.conf                  # Optional LIBVA_DRIVER_NAME=v4l2_request env config
├── systemd/
│   ├── user/
│   │   ├── omarchy-mem-cleaner.service
│   │   └── omarchy-startup-optimize.service
│   └── system/
│       ├── omarchy-mem-reclaim.service
│       ├── 99-orangepi-zero3-zram.conf
│       └── 20-orangepi-zero3-journald.conf
├── install-user.sh                        # Install user-level optimizations
├── install-system.sh                      # Install system-level optimizations (sudo)
└── uninstall.sh                           # Revert all changes
```

---

## Installation on Orange Pi Zero 3

```bash
git clone https://github.com/Klebiano/omarchy-orangepi-zero3-memory.git
cd omarchy-orangepi-zero3-memory

# 1. User-level optimizations (Hyprland, user services, startup cleanup loop)
./install-user.sh

# 2. System-level optimizations (CPU schedutil, microSD I/O, sysctl, ZRAM zstd, journald, kernel reclaim loop)
sudo ./install-system.sh
```

Reboot after running `install-system.sh` to apply `zram` `zstd` compression and start Hyprland without XWayland.

---

## Monitoring & logs

```bash
# Check startup service status
systemctl --user status omarchy-mem-cleaner.service omarchy-startup-optimize.service
systemctl status omarchy-mem-reclaim.service

# View cleanup logs
journalctl --user -u omarchy-mem-cleaner.service -n 30
journalctl -u omarchy-mem-reclaim.service -n 30
```

## Reverting

```bash
./uninstall.sh         # Revert user-level changes
sudo ./uninstall.sh    # Revert system-level changes
```
