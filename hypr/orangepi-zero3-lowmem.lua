-- Orange Pi Zero 3 (4 GiB RAM, Mali-G31) low-memory & performance Hyprland overrides for Omarchy.
-- Loaded from ~/.config/hypr/looknfeel.lua (never edits /usr/share/omarchy/).
-- Cuts compositor RAM/Shmem usage and reduces Mali-G31 GPU/CPU load via VFR and direct scanout.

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

  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
  },

  render = {
    -- Bypass compositor copy for fullscreen surfaces when supported
    direct_scanout = 1,
  },
})
