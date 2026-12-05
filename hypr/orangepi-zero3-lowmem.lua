-- Orange Pi Zero 3 (4 GiB RAM) low-memory Hyprland overrides for Omarchy.
-- Loaded from ~/.config/hypr/looknfeel.lua (never edits /usr/share/omarchy/).
-- Disables GPU-heavy effects (animations, blur, shadows) and XWayland to cut
-- compositor RAM and Shmem usage on the integrated Mali-G31 GPU.

hl.config({
  animations = {
    enabled = false,
  },

  decoration = {
    blur = {
      enabled = false,
    },
    shadow = {
      enabled = false,
    },
  },

  xwayland = {
    enabled = false,
  },
})
