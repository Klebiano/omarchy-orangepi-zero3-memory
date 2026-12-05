# Omarchy Memory Optimization — Orange Pi Zero 3 (SBC)

Conjunto de scripts, serviços `systemd`, ajustes de kernel/ZRAM e overrides do Hyprland criados especificamente para controlar o consumo de memória do **Omarchy Linux** no **SBC Orange Pi Zero 3** (Allwinner H618, GPU Mali-G31, 4 GiB RAM).

> **Segurança com o Omarchy:** nenhum arquivo em `/usr/share/omarchy/` é modificado. Todas as customizações ficam em `~/.config/`, `~/.local/bin/` e drop-ins em `/etc/`, preservando compatibilidade com `omarchy update`.

---

## Por que este projeto existe?

Em um **Orange Pi Zero 3 (4 GiB RAM / ~3.8 GiB utilizáveis)**, a instalação padrão do Omarchy inicia diversos daemons voltados a desktops/notebooks (ditado por voz Superwhisper, XWayland, Fcitx5, GVFS, portal Flatpak, acessibilidade AT-SPI, UPower, Power Profiles, animações/blur/sombras do compositor), consumindo **~1.6 GiB de RAM em repouso** sem nenhum aplicativo aberto.

Este projeto reduz o consumo base no startup e adiciona um **loop inteligente de limpeza condicional** que só atua quando a memória disponível (`MemAvailable`) cai abaixo de um limite configurado — evitando desgaste desnecessário no cartão SD/eMMC.

---

## O que é otimizado

### 1. Otimizações de usuário (`install-user.sh` — sem `sudo`)
- **Desativa e mascara serviços pesados opcionais no startup:**
  - `superwhisper.service` (daemon + indicator + cloud workers — ~230 MiB)
  - `omarchy-fcitx5.service` (~43 MiB)
  - `owed.service` (wallpaper engine daemon)
  - `gvfs-daemon.service` e `gvfs-metadata.service` (~45–50 MiB)
  - `at-spi-dbus-bus.service` (~25–30 MiB)
  - `xdg-document-portal.service` (~27 MiB)
- **Hyprland low-memory (`hypr/orangepi-zero3-lowmem.lua`):**
  - Desativa `animations`, `decoration.blur`, `decoration.shadow` e `xwayland` via `~/.config/hypr/looknfeel.lua` (economiza RAM do compositor e `Shmem` da GPU Mali-G31 integrada).
- **Serviços `systemd --user` no startup:**
  - `omarchy-startup-optimize.service`: garante que daemons opcionais não fiquem ativos ao subir a sessão gráfica.
  - `omarchy-mem-cleaner.service`: loop condicional que verifica `MemAvailable` a cada 60s e, quando cai abaixo de `900 MiB` (com cooldown de 180s), limpa caches seguros de usuário (`~/.cache/thumbnails`, temporários antigos em `/tmp` e `mesa_shader_cache` > 128 MiB).

### 2. Otimizações de sistema (`install-system.sh` — requer `sudo`)
- **Kernel VM (`sysctl/99-orangepi-zero3-memory.conf`):**
  - `vm.swappiness = 160` (prioriza comprimir páginas ociosas no ZRAM)
  - `vm.vfs_cache_pressure = 150` (recicla caches de dentries/inodes mais cedo)
  - `vm.page-cluster = 0` e `vm.watermark_boost_factor = 0`
- **ZRAM com `zstd` (`systemd/system/99-orangepi-zero3-zram.conf`):**
  - Configura `zram0` com `zram-size = ram` e `compression-algorithm = zstd` para maior taxa de compressão antes de tocar no swap em disco.
- **Limite de RAM do `systemd-journald` (`systemd/system/20-orangepi-zero3-journald.conf`):**
  - `RuntimeMaxUse=16M` e `SystemMaxUse=50M`.
- **Desativa serviços de notebook/mDNS desnecessários no SBC:**
  - `upower.service`, `power-profiles-daemon.service`, `avahi-daemon.service` e `avahi-daemon.socket`.
- **Loop condicional de reclaim no kernel (`omarchy-mem-reclaim.service`):**
  - Monitora `MemAvailable` a cada 60s; quando cai abaixo de `800 MiB` (cooldown de 300s), executa `sync`, `echo 3 > /proc/sys/vm/drop_caches`, `compact_memory` e `journalctl --vacuum-size=16M`.

---

## Estrutura do repositório

```text
├── hypr/
│   └── orangepi-zero3-lowmem.lua          # Overrides low-memory do Hyprland
├── scripts/
│   ├── omarchy-mem-cleaner.sh             # Loop condicional de limpeza (usuário)
│   ├── omarchy-mem-reclaim-root.sh        # Loop condicional de reclaim (kernel/root)
│   └── omarchy-startup-optimize.sh        # Script de startup da sessão
├── sysctl/
│   └── 99-orangepi-zero3-memory.conf      # Parâmetros vm.* do kernel
├── systemd/
│   ├── user/
│   │   ├── omarchy-mem-cleaner.service
│   │   └── omarchy-startup-optimize.service
│   └── system/
│       ├── omarchy-mem-reclaim.service
│       ├── 99-orangepi-zero3-zram.conf
│       └── 20-orangepi-zero3-journald.conf
├── install-user.sh                        # Instala otimizações de usuário
├── install-system.sh                      # Instala otimizações de sistema (sudo)
└── uninstall.sh                           # Reverte todas as alterações
```

---

## Como instalar no Orange Pi Zero 3

```bash
git clone https://github.com/Klebiano/omarchy-orangepi-zero3-memory.git
cd omarchy-orangepi-zero3-memory

# 1. Otimizações de usuário (Hyprland, serviços user, loop de limpeza no startup)
./install-user.sh

# 2. Otimizações de sistema (sysctl, ZRAM zstd, journald, serviços system, loop kernel reclaim)
sudo ./install-system.sh
```

Para aplicar o algoritmo `zstd` no ZRAM caso o dispositivo ainda esteja usando `lzo-rle`, reinicie o Orange Pi após o `install-system.sh`.

---

## Monitoramento e logs

```bash
# Status dos serviços no startup
systemctl --user status omarchy-mem-cleaner.service omarchy-startup-optimize.service
systemctl status omarchy-mem-reclaim.service

# Logs das limpezas executadas
journalctl --user -u omarchy-mem-cleaner.service -n 30
journalctl -u omarchy-mem-reclaim.service -n 30
```

## Como reverter

```bash
./uninstall.sh         # Reverte alterações de usuário
sudo ./uninstall.sh    # Reverte alterações de sistema
```
