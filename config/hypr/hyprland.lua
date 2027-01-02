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
require("config.presets")
require("config.workflows")
require("config.deskclock")

-- HyprMod managed settings
require("hyprland-gui")

-- Eco Mode state must load before config.glass so reloads preserve eco bypass
require("config.ecomode")

-- Liquid Glass reads noctalia.colors directly and overrides all noctalia.apply_theme() keys,
-- avoiding a redundant hl.config() pass on startup and reload.
require("config.glass").apply()
