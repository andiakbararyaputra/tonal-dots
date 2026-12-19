-- CachyOS Hyprland Configuration

require("config.animations")
require("config.autostart")
require("config.colors")
require("config.decorations")
require("config.variables")
require("config.environment")
require("config.inputs")
require("config.binds")
require("config.misc")
require("config.monitors")
require("config.windowrules")
require("config.autopip")
require("config.gamemode")
require("config.workspaces")
require("config.deskclock")

-- HyprMod managed settings
require("hyprland-gui")

-- For Noctalia Color templates
require("noctalia").apply_theme()

-- Eco Mode state must load before config.glass so reloads preserve eco bypass
require("config.ecomode")

-- Liquid Glass shader, dynamic tint, and translucent rim borders (must run after noctalia)
require("config.glass").apply()
