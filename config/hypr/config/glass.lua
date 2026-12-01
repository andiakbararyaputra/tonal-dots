-- Balanced Liquid Glass engine for Hyprland (acrylic refraction + Noctalia palette sync)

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

local function build_blur_config(use_acrylic, tint_rgb)
    local blur = {
        enabled = true,
        variant = use_acrylic and VARIANT_ACRYLIC or VARIANT_KAWASE,
        size = use_acrylic and 6 or 5,
        passes = use_acrylic and 3 or 4,
        ignore_opacity = true,
        new_optimizations = true,
        special = true,
        popups = true,
        popups_ignorealpha = 0.2,
        noise = 0.015,
        contrast = 0.95,
        brightness = 1.0,
        vibrancy = 0.22,
        vibrancy_darkness = 0.10,
    }
    if use_acrylic then
        blur.acrylic = {
            refraction = 18,
            bulb = 36,
            clarity = 0.62,
            aberration = 0.018,
            tint = "rgba(" .. tint_rgb .. "18)",
        }
    end
    return blur
end

-- Register Noctalia layer blur rules once at module load so apply()/refresh() never duplicate them.
hl.layer_rule({
    name = "noctalia-glass-blur",
    match = { namespace = "^noctalia-(bar-|panel|attached-panel|notification|osd|window-switcher|overview-launcher|dock).*" },
    blur = true,
    ignore_alpha = 0.25,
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

function M.apply(reload_palette)
    if file_exists(GAMEMODE_FILE) then
        gaming_bypass = true
    end
    local palette = load_palette(reload_palette == true)
    local tint_rgb = blend_hex(palette.primary, palette.on_surface, 0.45)
    local use_acrylic = M.is_active()

    hl.config({
        general = {
            col = {
                active_border = {
                    colors = {
                        "rgba(" .. palette.on_surface .. "66)",
                        "rgba(" .. palette.primary .. "88)",
                        "rgba(" .. palette.secondary .. "55)",
                    },
                    angle = 45,
                },
                inactive_border = {
                    colors = {
                        "rgba(" .. palette.on_surface .. "2a)",
                        "rgba(" .. palette.surface .. "40)",
                    },
                    angle = 45,
                },
            },
        },
        decoration = {
            blur = build_blur_config(use_acrylic, tint_rgb),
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
    local use_acrylic = M.is_enabled() and not gaming_bypass
    hl.config({
        decoration = {
            blur = {
                variant = use_acrylic and VARIANT_ACRYLIC or VARIANT_KAWASE,
                size = use_acrylic and 6 or 5,
                passes = use_acrylic and 3 or 4,
            },
        },
    })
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
