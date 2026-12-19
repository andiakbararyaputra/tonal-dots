-- Smoked Crystal (Dark) / Milky Frosted (Light) Liquid Glass engine for Hyprland
-- Syncs specular bevels, inner glow, acrylic tint, elevation shadow, dim_inactive, and tonal glass groupbar from Noctalia

local VARIANT_KAWASE  = 0
local VARIANT_ACRYLIC = 8

local RUNTIME_DIR   = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local DISABLED_FILE = RUNTIME_DIR .. "/tonal-glass-disabled"
local GAMEMODE_FILE = RUNTIME_DIR .. "/tonal-gamemode-active"
local ECO_FILE      = RUNTIME_DIR .. "/tonal-eco-active"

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
local eco_bypass    = file_exists(ECO_FILE)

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
        primary      = extract_hex(colors.primary,      "94cdf6"),
        secondary    = extract_hex(colors.secondary,    "b7c9d8"),
        on_secondary = extract_hex(colors.on_secondary, "21323f"),
        surface      = extract_hex(colors.surface,      "101417"),
        on_surface   = extract_hex(colors.on_surface,   "dfe3e8"),
        error        = extract_hex(colors.error,        "ffb4ab"),
        on_error     = extract_hex(colors.on_error,     "690005"),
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
            noise = 0.010,
            contrast = is_light and 0.94 or 0.98,
            brightness = is_light and 1.04 or 0.98,
            vibrancy = 0.18,
            vibrancy_darkness = is_light and 0.04 or 0.06,
        }
    end

    local tint_rgb = is_light
        and blend_hex("f6f9ff", palette.primary, 0.10)
        or blend_hex(palette.surface, blend_hex("c6d8ec", palette.primary, 0.42), 0.24)
    local tint_alpha = is_light and "62" or "3f"

    return {
        enabled = true,
        variant = VARIANT_ACRYLIC,
        size = 8,
        passes = 3,
        ignore_opacity = true,
        new_optimizations = true,
        special = false,
        popups = true,
        popups_ignorealpha = 0.15,
        noise = is_light and 0.010 or 0.011,
        contrast = is_light and 0.96 or 1.04,
        brightness = is_light and 1.08 or 0.92,
        vibrancy = is_light and 0.20 or 0.24,
        vibrancy_darkness = is_light and 0.04 or 0.14,
        acrylic = {
            refraction = is_light and 28 or 30,
            bulb = 74,
            clarity = 0.08,
            aberration = is_light and 0.016 or 0.018,
            tint = "rgba(" .. tint_rgb .. tint_alpha .. ")",
        },
    }
end

local function build_borders(is_light, palette)
    if is_light then
        return {
            active_border = {
                colors = {
                    "rgba(ffffffeb)",
                    "rgba(ffffff66)",
                    "rgba(" .. palette.primary .. "a8)",
                    "rgba(ffffffd4)",
                },
                angle = 45,
            },
            inactive_border = {
                colors = {
                    "rgba(ffffff99)",
                    "rgba(" .. palette.surface .. "4d)",
                    "rgba(ffffff7a)",
                },
                angle = 45,
            },
        }
    end

    return {
        active_border = {
            colors = {
                "rgba(ffffffcc)",
                "rgba(ffffff2b)",
                "rgba(" .. palette.primary .. "b0)",
                "rgba(ffffff8a)",
            },
            angle = 45,
        },
        inactive_border = {
            colors = {
                "rgba(ffffff59)",
                "rgba(" .. palette.surface .. "6b)",
                "rgba(ffffff33)",
            },
            angle = 45,
        },
    }
end

local function build_glow(use_acrylic, is_light, palette)
    if not use_acrylic then
        return { enabled = false }
    end

    if is_light then
        return {
            enabled = true,
            range = 11,
            render_power = 2,
            color = {
                colors = {
                    "rgba(ffffff82)",
                    "rgba(ffffff1c)",
                    "rgba(" .. blend_hex("ffffff", palette.primary, 0.25) .. "5c)",
                },
                angle = 45,
            },
            color_inactive = {
                colors = {
                    "rgba(ffffff45)",
                    "rgba(ffffff0d)",
                    "rgba(ffffff2e)",
                },
                angle = 45,
            },
        }
    end

    return {
        enabled = true,
        range = 11,
        render_power = 2,
        color = {
            colors = {
                "rgba(ffffff5c)",
                "rgba(ffffff10)",
                "rgba(" .. blend_hex("ffffff", palette.primary, 0.35) .. "42)",
            },
            angle = 45,
        },
        color_inactive = {
            colors = {
                "rgba(ffffff26)",
                "rgba(ffffff08)",
                "rgba(ffffff1a)",
            },
            angle = 45,
        },
    }
end

local function build_shadow(enabled, is_light)
    if not enabled then
        return { enabled = false }
    end

    return {
        enabled = true,
        range = 22,
        render_power = 3,
        offset = { 0, 6 },
        color = is_light and "rgba(0000002e)" or "rgba(00000042)",
        color_inactive = is_light and "rgba(0000001a)" or "rgba(00000026)",
    }
end

local function build_group(is_light, palette, use_groupbar_blur)
    local active_top = is_light
        and blend_hex("ffffff", palette.primary, 0.26)
        or blend_hex(palette.surface, palette.primary, 0.36)
    local active_bottom = is_light
        and blend_hex("ffffff", palette.secondary, 0.18)
        or blend_hex(palette.surface, palette.secondary, 0.22)
    local inactive_bg = is_light
        and blend_hex(palette.surface, "ffffff", 0.35)
        or blend_hex(palette.surface, palette.on_surface, 0.08)
    local locked_inactive_bg = blend_hex(palette.surface, palette.error, is_light and 0.14 or 0.16)

    local active_alpha   = is_light and "d9" or "cc"
    local inactive_alpha = is_light and "9e" or "8f"
    local border_glint   = is_light and "rgba(ffffffe0)" or "rgba(ffffffb8)"
    local border_accent  = "rgba(" .. palette.primary .. (is_light and "b3)" or "b8)")
    local border_muted   = is_light
        and ("rgba(" .. blend_hex("ffffff", palette.surface, 0.25) .. "80)")
        or ("rgba(" .. blend_hex(palette.surface, "ffffff", 0.18) .. "6b)")
    local error_glint = blend_hex(palette.error, "ffffff", is_light and 0.25 or 0.18)

    return {
        col = {
            border_active = {
                colors = { border_glint, border_accent },
                angle = 45,
            },
            border_inactive = border_muted,
            border_locked_active = {
                colors = {
                    "rgba(" .. palette.error .. "d9)",
                    "rgba(" .. error_glint .. "b3)",
                },
                angle = 45,
            },
            border_locked_inactive = "rgba(" .. blend_hex(palette.surface, palette.error, 0.28) .. "66)",
        },
        groupbar = {
            blur = use_groupbar_blur,
            col = {
                active = {
                    colors = {
                        "rgba(" .. active_top .. active_alpha .. ")",
                        "rgba(" .. active_bottom .. active_alpha .. ")",
                    },
                    angle = 90,
                },
                inactive = "rgba(" .. inactive_bg .. inactive_alpha .. ")",
                locked_active = "rgba(" .. palette.error .. "d9)",
                locked_inactive = "rgba(" .. locked_inactive_bg .. (is_light and "9e)" or "8c)"),
            },
            text_color = "rgba(" .. palette.on_surface .. "f2)",
            text_color_inactive = "rgba(" .. palette.on_surface .. (is_light and "b8)" or "b3)"),
            text_color_locked_active = "rgba(" .. palette.on_error .. "f2)",
            text_color_locked_inactive = "rgba(" .. palette.on_surface .. (is_light and "a6)" or "9e)"),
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
    return M.is_enabled() and not gaming_bypass and not eco_bypass
end

function M.apply(reload_palette, from_bypass)
    if not from_bypass then
        gaming_bypass = file_exists(GAMEMODE_FILE)
        eco_bypass = file_exists(ECO_FILE)
    end
    local palette = load_palette(reload_palette == true)
    local is_light = hex_luma(palette.surface) >= 0.5
    local use_acrylic = M.is_active()

    hl.config({
        general = {
            col = build_borders(is_light, palette),
        },
        group = build_group(is_light, palette, not eco_bypass),
        decoration = {
            dim_inactive = not gaming_bypass,
            dim_strength = 0.06,
            blur = build_blur_config(use_acrylic, is_light, palette),
            glow = build_glow(use_acrylic, is_light, palette),
            shadow = build_shadow(not eco_bypass, is_light),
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

function M.set_eco_bypass(flag)
    eco_bypass = (flag == true)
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
        hl.exec_cmd("noctalia msg osd-show sparkles 'Liquid Glass: On'")
    else
        hl.exec_cmd("noctalia msg osd-show sparkles 'Liquid Glass: Off (Kawase)'")
    end
    return enabled
end

return M
