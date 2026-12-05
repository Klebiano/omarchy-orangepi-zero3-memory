# Omarchy Memory Optimization — Orange Pi Zero 3 (SBC)

Memory optimization scripts, `systemd` startup services, kernel/ZRAM tuning, and Hyprland overrides tailored for running **Omarchy Linux** smoothly on the **Orange Pi Zero 3 SBC** (Allwinner H618, Mali-G31 GPU, 4 GiB RAM).

![Orange Pi Zero 3 Omarchy Demo](assets/orangepi-zero3-demo.gif)

> **Omarchy-safe:** No files in `/usr/share/omarchy/` are modified. All customizations live under `~/.config/`, `~/.local/bin/`, and `/etc/` drop-ins, staying fully compatible with `omarchy update`.

---

## Why this project exists

On an **Orange Pi Zero 3 (4 GiB RAM / ~3.8 GiB usable)**, the default Omarchy desktop starts several background daemons designed for full desktops/laptops (Superwhisper voice dictation, XWayland, Fcitx5, GVFS, Flatpak document portal, AT-SPI accessibility, UPower, Power Profiles, and GPU-heavy compositor animations/blur/shadows), consuming **~1.6 GiB of RAM at idle** with no apps open.

This project cuts baseline startup memory usage and runs a **conditional memory cleanup loop** that only triggers when `MemAvailable` drops below a safe threshold — keeping RAM under control without causing unnecessary SD/eMMC wear.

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
- **Hyprland low-memory overrides (`hypr/orangepi-zero3-lowmem.lua`):**
  - Disables `animations`, `decoration.blur`, `decoration.shadow`, and `xwayland` via `~/.config/hypr/looknfeel.lua` (cuts compositor RAM and shared GPU `Shmem` buffers on Mali-G31).
- **Startup `systemd --user` services:**
  - `omarchy-startup-optimize.service`: ensures optional daemons remain stopped when the graphical session starts.
  - `omarchy-mem-cleaner.service`: conditional cleanup loop checking `MemAvailable` every 60s; when it drops below `900 MiB` (180s cooldown), cleans safe user caches (`~/.cache/thumbnails`, stale `/tmp` files, and `mesa_shader_cache` > 128 MiB).

### 2. System-level optimizations (`install-system.sh` — requires `sudo`)
- **Kernel VM tuning (`sysctl/99-orangepi-zero3-memory.conf`):**
  - `vm.swappiness = 160` (prefers compressing cold anonymous pages into ZRAM)
  - `vm.vfs_cache_pressure = 150` (reclaims dentry/inode caches earlier)
  - `vm.page-cluster = 0` & `vm.watermark_boost_factor = 0`
- **ZRAM with `zstd` (`systemd/system/99-orangepi-zero3-zram.conf`):**
  - Configures `zram0` with `zram-size = ram` and `compression-algorithm = zstd` for higher compression ratio before touching disk swap.
- **Journald RAM cap (`systemd/system/20-orangepi-zero3-journald.conf`):**
  - `RuntimeMaxUse=16M` and `SystemMaxUse=50M`.
- **Disables laptop/mDNS services unnecessary on the SBC:**
  - `upower.service`, `power-profiles-daemon.service`, `avahi-daemon.service`, and `avahi-daemon.socket`.
- **Conditional kernel reclaim loop (`omarchy-mem-reclaim.service`):**
  - Monitors `MemAvailable` every 60s; when it drops below `800 MiB` (300s cooldown), runs `sync`, `echo 3 > /proc/sys/vm/drop_caches`, `compact_memory`, and `journalctl --vacuum-size=16M`.

---

## Repository structure

```text
├── assets/
│   └── orangepi-zero3-demo.gif            # Live demo: opening btop & fastfetch on Orange Pi Zero 3
├── hypr/
│   └── orangepi-zero3-lowmem.lua          # Low-memory Hyprland overrides
├── scripts/
│   ├── omarchy-mem-cleaner.sh             # Conditional user-space cleanup loop
│   ├── omarchy-mem-reclaim-root.sh        # Conditional kernel reclaim loop (root)
│   └── omarchy-startup-optimize.sh        # Session startup optimization script
├── sysctl/
│   └── 99-orangepi-zero3-memory.conf      # Kernel VM parameters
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

# 2. System-level optimizations (sysctl, ZRAM zstd, journald, system services, kernel reclaim loop)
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
