-- Milky Frosted Liquid Glass engine for Hyprland (thick bevel, inner glow, creamy acrylic + Noctalia sync)

local VARIANT_KAWASE  = 0
local VARIANT_ACRYLIC = 8

local RUNTIME_DIR   = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local DISABLED_FILE = RUNTIME_DIR .. "/tonal-glass-disabled"
local GAMEMODE_FILE = RUNTIME_DIR .. "/tonal-gamemode-active"

local M = {}

local function file_exists(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

local gaming_bypass = file_exists(GAMEMODE_FILE)

local function extract_hex(color_str, fallback)
    if type(color_str) ~= "string" then
        return fallback
    end
    local hex = color_str:match("rgb%((%x%x%x%x%x%x)%)")
        or color_str:match("#(%x%x%x%x%x%x)")
        or color_str:match("^(%x%x%x%x%x%x)$")
    if hex then
        return hex:lower()
    end
    return fallback
end

local function hex_luma(hex)
    local r = tonumber(hex:sub(1, 2), 16) or 0
    local g = tonumber(hex:sub(3, 4), 16) or 0
    local b = tonumber(hex:sub(5, 6), 16) or 0
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0
end

local function blend_hex(hex_a, hex_b, t)
    local ar = tonumber(hex_a:sub(1, 2), 16) or 0
    local ag = tonumber(hex_a:sub(3, 4), 16) or 0
    local ab = tonumber(hex_a:sub(5, 6), 16) or 0
    local br = tonumber(hex_b:sub(1, 2), 16) or 0
    local bg = tonumber(hex_b:sub(3, 4), 16) or 0
    local bb = tonumber(hex_b:sub(5, 6), 16) or 0

    local r = math.floor(ar + (br - ar) * t + 0.5)
    local g = math.floor(ag + (bg - ag) * t + 0.5)
    local b = math.floor(ab + (bb - ab) * t + 0.5)
    return string.format("%02x%02x%02x", r, g, b)
end

local function load_palette(reload_module)
    if reload_module then
        package.loaded["noctalia"] = nil
    end
    local ok, noct = pcall(require, "noctalia")
    local colors = (ok and type(noct) == "table" and type(noct.colors) == "table") and noct.colors or {}
    return {
        primary    = extract_hex(colors.primary,    "94cdf6"),
        secondary  = extract_hex(colors.secondary,  "b7c9d8"),
        surface    = extract_hex(colors.surface,    "101417"),
        on_surface = extract_hex(colors.on_surface, "dfe3e8"),
    }
end

local function build_blur_config(use_acrylic, is_light, palette)
    if not use_acrylic then
        return {
            enabled = true,
            variant = VARIANT_KAWASE,
            size = 5,
            passes = 2,
            ignore_opacity = true,
            new_optimizations = true,
            special = false,
            popups = true,
            popups_ignorealpha = 0.15,
            noise = 0.012,
            contrast = 0.92,
            brightness = is_light and 1.05 or 1.0,
            vibrancy = 0.18,
            vibrancy_darkness = 0.05,
        }
    end

    local tint_rgb = is_light
        and blend_hex("f4f8ff", palette.primary, 0.12)
        or blend_hex(palette.surface, blend_hex("d8e6f8", palette.primary, 0.35), 0.35)
    local tint_alpha = is_light and "52" or "2e"

    return {
        enabled = true,
        variant = VARIANT_ACRYLIC,
        size = 7,
        passes = 2,
        ignore_opacity = true,
        new_optimizations = true,
        special = false,
        popups = true,
        popups_ignorealpha = 0.15,
        noise = is_light and 0.012 or 0.014,
        contrast = is_light and 0.92 or 0.96,
        brightness = is_light and 1.12 or 0.95,
        vibrancy = is_light and 0.18 or 0.22,
        vibrancy_darkness = is_light and 0.05 or 0.14,
        acrylic = {
            refraction = 28,
            bulb = 72,
            clarity = is_light and 0.28 or 0.26,
            aberration = 0.022,
            tint = "rgba(" .. tint_rgb .. tint_alpha .. ")",
        },
    }
end

local function build_borders(is_light, palette)
    if is_light then
        return {
            active_border = {
                colors = {
                    "rgba(ffffffd9)",
                    "rgba(ffffff4d)",
                    "rgba(" .. palette.primary .. "88)",
                    "rgba(ffffffbf)",
                },
                angle = 45,
            },
            inactive_border = {
                colors = {
                    "rgba(ffffff80)",
                    "rgba(ffffff2b)",
                    "rgba(ffffff66)",
                },
                angle = 45,
            },
        }
    end

    return {
        active_border = {
            colors = {
                "rgba(ffffffa8)",
                "rgba(ffffff2e)",
                "rgba(" .. palette.primary .. "8c)",
                "rgba(ffffff80)",
            },
            angle = 45,
        },
        inactive_border = {
            colors = {
                "rgba(ffffff42)",
                "rgba(" .. palette.surface .. "55)",
                "rgba(ffffff2b)",
            },
            angle = 45,
        },
    }
end

local function build_glow(use_acrylic, is_light)
    if not use_acrylic then
        return { enabled = false }
    end

    if is_light then
        return {
            enabled = true,
            range = 12,
            render_power = 2,
            color = {
                colors = {
                    "rgba(ffffff78)",
                    "rgba(ffffff18)",
                    "rgba(ffffff52)",
                },
                angle = 45,
            },
            color_inactive = {
                colors = {
                    "rgba(ffffff40)",
                    "rgba(ffffff0d)",
                    "rgba(ffffff2b)",
                },
                angle = 45,
            },
        }
    end

    return {
        enabled = true,
        range = 12,
        render_power = 2,
        color = {
            colors = {
                "rgba(ffffff58)",
                "rgba(ffffff12)",
                "rgba(ffffff3a)",
            },
            angle = 45,
        },
        color_inactive = {
            colors = {
                "rgba(ffffff29)",
                "rgba(ffffff08)",
                "rgba(ffffff1c)",
            },
            angle = 45,
        },
    }
end

-- Register Noctalia layer blur rules once at module load so apply()/refresh() never duplicate them.
hl.layer_rule({
    name = "noctalia-glass-blur",
    match = { namespace = "^noctalia-(bar-|panel|attached-panel|notification|osd|window-switcher|overview-launcher|dock).*" },
    blur = true,
    ignore_alpha = 0.15,
})

hl.layer_rule({
    name = "noctalia-glass-popups",
    match = { namespace = "^noctalia-(bar-|panel|attached-panel).*" },
    blur_popups = true,
})

function M.is_enabled()
    return not file_exists(DISABLED_FILE)
end

function M.is_active()
    return M.is_enabled() and not (gaming_bypass or file_exists(GAMEMODE_FILE))
end

function M.apply(reload_palette, from_bypass)
    if not from_bypass then
        gaming_bypass = file_exists(GAMEMODE_FILE)
    end
    local palette = load_palette(reload_palette == true)
    local is_light = hex_luma(palette.surface) >= 0.5
    local use_acrylic = M.is_active()

    hl.config({
        general = {
            col = build_borders(is_light, palette),
        },
        decoration = {
            blur = build_blur_config(use_acrylic, is_light, palette),
            glow = build_glow(use_acrylic, is_light),
        },
    })
end

function M.refresh()
    package.loaded["noctalia"] = nil
    local ok, noct = pcall(require, "noctalia")
    if ok and type(noct) == "table" and type(noct.apply_theme) == "function" then
        noct.apply_theme()
    end
    M.apply(false)
end

function M.set_gaming_bypass(flag)
    gaming_bypass = (flag == true)
    M.apply(false, true)
end

function M.toggle()
    if M.is_enabled() then
        local f = io.open(DISABLED_FILE, "w")
        if f then
            f:write("1\n")
            f:close()
        end
    else
        os.remove(DISABLED_FILE)
    end
    M.apply(false)
    local enabled = M.is_enabled()
    if enabled then
        hl.exec_cmd("noctalia msg notification-show 'Liquid Glass' 'Enabled'")
    else
        hl.exec_cmd("noctalia msg notification-show 'Liquid Glass' 'Disabled (Kawase Blur)'")
    end
    return enabled
end

return M
