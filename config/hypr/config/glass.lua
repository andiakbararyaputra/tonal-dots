-- Smoked Crystal (Dark) / Milky Frosted (Light) Liquid Glass engine for Hyprland
-- Syncs specular bevels, inner glow, acrylic tint, elevation shadow, dim_inactive, and tonal glass groupbar from Noctalia

local VARIANT_KAWASE  = 0
local VARIANT_ACRYLIC = 8

local RUNTIME_DIR   = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local STATE_HOME    = os.getenv("XDG_STATE_HOME") or ((os.getenv("HOME") or "") .. "/.local/state")
local STATE_DIR     = STATE_HOME .. "/noctalia"
local PRESET_FILE   = STATE_DIR .. "/look-preset"
local DISABLED_FILE = RUNTIME_DIR .. "/tonal-glass-disabled"
local GAMEMODE_FILE = RUNTIME_DIR .. "/tonal-gamemode-active"
local ECO_FILE      = RUNTIME_DIR .. "/tonal-eco-active"

local DEFAULT_PRESET = "crystal"
local PRESET_ORDER = { "crystal", "editorial", "zen", "ink" }
local PRESET_INDEX = { crystal = 1, editorial = 2, zen = 3, ink = 4 }
local DEFAULT_REFRACTION = { dark = 32, light = 28 }
local DEFAULT_VIBRANCY   = { dark = 0.28, light = 0.22 }
local DEFAULT_SHADOW_OFFSET = { 0, 5 }
local PRESETS = {
    crystal = {
        id = "crystal",
        label = "Liquid Crystal",
        gaps_in = 5,
        gaps_out = 11,
        border_size = 2,
        rounding = 22,
        rounding_power = 3.0,
        dim_strength = 0.07,
        blur_mode = "acrylic",
        acrylic_refraction = { dark = 32, light = 28 },
        acrylic_clarity = 0.06,
        vibrancy = { dark = 0.28, light = 0.22 },
        glow = true,
        shadow_range = 18,
        shadow_offset = { 0, 5 },
        border_style = "specular",
    },
    editorial = {
        id = "editorial",
        label = "Editorial Air",
        gaps_in = 8,
        gaps_out = 16,
        border_size = 1,
        rounding = 22,
        rounding_power = 3.0,
        dim_strength = 0.05,
        blur_mode = "acrylic",
        acrylic_refraction = { dark = 24, light = 22 },
        acrylic_clarity = 0.14,
        vibrancy = { dark = 0.30, light = 0.24 },
        glow = true,
        shadow_range = 22,
        shadow_offset = { 0, 6 },
        border_style = "hairline_specular",
    },
    zen = {
        id = "zen",
        label = "Focus Zen",
        gaps_in = 3,
        gaps_out = 6,
        border_size = 1,
        rounding = 16,
        rounding_power = 2.6,
        dim_strength = 0.14,
        blur_mode = "kawase",
        glow = false,
        shadow_range = 16,
        shadow_offset = { 0, 4 },
        border_style = "muted",
    },
    ink = {
        id = "ink",
        label = "Minimal Ink",
        gaps_in = 5,
        gaps_out = 10,
        border_size = 1,
        rounding = 14,
        rounding_power = 2.4,
        dim_strength = 0.04,
        blur_mode = "kawase",
        glow = false,
        shadow_range = 12,
        shadow_offset = { 0, 3 },
        border_style = "hairline_tonal",
    },
}

local M = {}

local function sh_quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function read_preset_id()
    local f = io.open(PRESET_FILE, "r")
    if not f then
        return DEFAULT_PRESET
    end
    local raw = f:read("*l") or ""
    f:close()
    local id = raw:match("^%s*(.-)%s*$")
    if PRESETS[id] then
        return id
    end
    return DEFAULT_PRESET
end

local last_apply_sig = nil
local last_preset_id = nil
local last_preset_file_ok = false

local function ensure_state_dir()
    os.execute("mkdir -p " .. sh_quote(STATE_DIR))
end

local function write_preset_id(id)
    local tmp = PRESET_FILE .. ".tmp"
    local f = io.open(tmp, "w")
    if not f then
        ensure_state_dir()
        f = io.open(tmp, "w")
        if not f then
            return false
        end
    end
    f:write(id, "\n")
    f:close()
    local ok = os.rename(tmp, PRESET_FILE)
    if not ok then
        os.remove(tmp)
        return false
    end
    last_preset_id = id
    last_preset_file_ok = true
    return true
end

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

local function hex_to_rgb(hex)
    local n = tonumber(hex, 16) or 0
    return (n >> 16) & 0xff, (n >> 8) & 0xff, n & 0xff
end

local function hex_luma(hex)
    local r, g, b = hex_to_rgb(hex)
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0
end

local function blend_hex(hex_a, hex_b, t)
    local ar, ag, ab = hex_to_rgb(hex_a)
    local br, bg, bb = hex_to_rgb(hex_b)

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

local function build_blur_config(use_acrylic, is_light, palette, preset)
    if not use_acrylic then
        return {
            enabled = true,
            variant = VARIANT_KAWASE,
            size = 5,
            passes = 2,
            xray = true,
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
        and blend_hex("f6f9ff", palette.primary, 0.12)
        or blend_hex(palette.surface, blend_hex("d0e2f5", palette.primary, 0.48), 0.28)
    local tint_alpha = is_light and "68" or "47"
    local ref = (preset and preset.acrylic_refraction) or DEFAULT_REFRACTION
    local vib = (preset and preset.vibrancy) or DEFAULT_VIBRANCY
    local clarity = (preset and preset.acrylic_clarity) or 0.06

    return {
        enabled = true,
        variant = VARIANT_ACRYLIC,
        size = 8,
        passes = 2,
        xray = true,
        ignore_opacity = true,
        new_optimizations = true,
        special = false,
        popups = true,
        popups_ignorealpha = 0.15,
        noise = is_light and 0.011 or 0.012,
        contrast = is_light and 0.96 or 1.04,
        brightness = is_light and 1.08 or 0.92,
        vibrancy = is_light and vib.light or vib.dark,
        vibrancy_darkness = is_light and 0.04 or 0.14,
        acrylic = {
            refraction = is_light and ref.light or ref.dark,
            bulb = 74,
            clarity = clarity,
            aberration = is_light and 0.016 or 0.018,
            tint = "rgba(" .. tint_rgb .. tint_alpha .. ")",
        },
    }
end

local function build_borders(is_light, palette, style)
    if style == "hairline_specular" then
        if is_light then
            return {
                active_border = {
                    colors = {
                        "rgba(fffffff0)",
                        "rgba(ffffff52)",
                        "rgba(" .. palette.primary .. "94)",
                        "rgba(ffffffcc)",
                    },
                    angle = 45,
                },
                inactive_border = {
                    colors = {
                        "rgba(ffffff7d)",
                        "rgba(" .. palette.surface .. "3d)",
                        "rgba(ffffff61)",
                    },
                    angle = 45,
                },
            }
        end
        return {
            active_border = {
                colors = {
                    "rgba(ffffffd9)",
                    "rgba(ffffff24)",
                    "rgba(" .. palette.primary .. "99)",
                    "rgba(ffffff75)",
                },
                angle = 45,
            },
            inactive_border = {
                colors = {
                    "rgba(ffffff47)",
                    "rgba(" .. palette.surface .. "59)",
                    "rgba(ffffff29)",
                },
                angle = 45,
            },
        }
    end

    if style == "muted" then
        if is_light then
            return {
                active_border = {
                    colors = {
                        "rgba(" .. blend_hex(palette.surface, palette.primary, 0.45) .. "99)",
                        "rgba(" .. palette.surface .. "66)",
                    },
                    angle = 45,
                },
                inactive_border = "rgba(" .. blend_hex(palette.surface, palette.on_surface, 0.12) .. "47)",
            }
        end
        return {
            active_border = {
                colors = {
                    "rgba(" .. blend_hex(palette.surface, palette.primary, 0.50) .. "8f)",
                    "rgba(" .. blend_hex(palette.surface, palette.on_surface, 0.14) .. "59)",
                },
                angle = 45,
            },
            inactive_border = "rgba(" .. blend_hex(palette.surface, palette.on_surface, 0.10) .. "3d)",
        }
    end

    if style == "hairline_tonal" then
        if is_light then
            return {
                active_border = "rgba(" .. blend_hex(palette.on_surface, palette.primary, 0.42) .. "99)",
                inactive_border = "rgba(" .. palette.on_surface .. "2b)",
            }
        end
        return {
            active_border = "rgba(" .. blend_hex(palette.surface, palette.primary, 0.65) .. "b8)",
            inactive_border = "rgba(" .. palette.on_surface .. "26)",
        }
    end

    -- Default: "specular" (Liquid Crystal)
    if is_light then
        return {
            active_border = {
                colors = {
                    "rgba(fffffff2)",
                    "rgba(" .. palette.primary .. "b8)",
                    "rgba(" .. palette.secondary .. "66)",
                    "rgba(ffffffcf)",
                },
                angle = 45,
            },
            inactive_border = {
                colors = {
                    "rgba(ffffff85)",
                    "rgba(" .. palette.surface .. "45)",
                    "rgba(ffffff66)",
                },
                angle = 45,
            },
        }
    end

    return {
        active_border = {
            colors = {
                "rgba(ffffffd9)",
                "rgba(" .. palette.primary .. "c4)",
                "rgba(" .. palette.secondary .. "59)",
                "rgba(ffffff7a)",
            },
            angle = 45,
        },
        inactive_border = {
            colors = {
                "rgba(ffffff2e)",
                "rgba(" .. palette.surface .. "73)",
                "rgba(ffffff17)",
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
            range = 14,
            render_power = 2,
            color = {
                colors = {
                    "rgba(ffffff8a)",
                    "rgba(ffffff20)",
                    "rgba(" .. blend_hex("ffffff", palette.primary, 0.35) .. "61)",
                },
                angle = 45,
            },
            color_inactive = {
                colors = {
                    "rgba(ffffff38)",
                    "rgba(ffffff0a)",
                    "rgba(ffffff24)",
                },
                angle = 45,
            },
        }
    end

    return {
        enabled = true,
        range = 14,
        render_power = 2,
        color = {
            colors = {
                "rgba(ffffff66)",
                "rgba(ffffff14)",
                "rgba(" .. blend_hex("ffffff", palette.primary, 0.42) .. "4d)",
            },
            angle = 45,
        },
        color_inactive = {
            colors = {
                "rgba(ffffff1c)",
                "rgba(ffffff08)",
                "rgba(ffffff14)",
            },
            angle = 45,
        },
    }
end

local function build_shadow(enabled, is_light, preset)
    if not enabled then
        return { enabled = false }
    end

    return {
        enabled = true,
        range = (preset and preset.shadow_range) or 18,
        render_power = 3,
        offset = (preset and preset.shadow_offset) or DEFAULT_SHADOW_OFFSET,
        color = is_light and "rgba(00000030)" or "rgba(0000004f)",
        color_inactive = is_light and "rgba(00000017)" or "rgba(00000029)",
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

-- Register per-namespace Noctalia layer animation styles once at module load (VFR-safe).
hl.layer_rule({
    name = "noctalia-anim-panels",
    match = { namespace = "^noctalia-(panel|attached-panel|overview-launcher|window-switcher).*" },
    animation = "popin 92%",
})

hl.layer_rule({
    name = "noctalia-anim-notification",
    match = { namespace = "^noctalia-notification.*" },
    animation = "slide top",
})

hl.layer_rule({
    name = "noctalia-anim-osd",
    match = { namespace = "^noctalia-osd.*" },
    animation = "popin 88%",
})

hl.layer_rule({
    name = "noctalia-anim-dock",
    match = { namespace = "^noctalia-dock.*" },
    animation = "slide bottom",
})

hl.layer_rule({
    name = "noctalia-anim-bar",
    match = { namespace = "^noctalia-bar-.*" },
    animation = "slide top",
})

hl.layer_rule({
    name = "noctalia-anim-bar-media-rail",
    match = { namespace = "^noctalia-bar-media_rail.*" },
    animation = "slide right",
})

function M.get_preset()
    return read_preset_id()
end

function M.get_preset_label(id)
    local key = id or read_preset_id()
    local preset = PRESETS[key] or PRESETS[DEFAULT_PRESET]
    return preset.label
end

function M.list_presets()
    local out = {}
    for _, id in ipairs(PRESET_ORDER) do
        local p = PRESETS[id]
        out[#out + 1] = { id = p.id, label = p.label }
    end
    return out
end

function M.is_enabled()
    return not file_exists(DISABLED_FILE)
end

function M.is_active()
    local preset = PRESETS[read_preset_id()]
    return (preset.blur_mode == "acrylic") and M.is_enabled() and not gaming_bypass and not eco_bypass
end

local function apply_internal(reload_palette, from_bypass, skip_if_unchanged, known_enabled)
    if not from_bypass then
        gaming_bypass = file_exists(GAMEMODE_FILE)
        eco_bypass = file_exists(ECO_FILE)
    end
    local preset_id = read_preset_id()
    local preset = PRESETS[preset_id]
    local palette = load_palette(reload_palette == true)
    local enabled = (known_enabled ~= nil) and known_enabled or M.is_enabled()
    local sig = preset_id
        .. (enabled and "|1" or "|0")
        .. (gaming_bypass and "1" or "0")
        .. (eco_bypass and "1|" or "0|")
        .. palette.primary .. "|" .. palette.secondary .. "|" .. palette.on_secondary
        .. "|" .. palette.surface .. "|" .. palette.on_surface
        .. "|" .. palette.error .. "|" .. palette.on_error
    if skip_if_unchanged and sig == last_apply_sig then
        return
    end
    last_apply_sig = sig

    local is_light = hex_luma(palette.surface) >= 0.5
    local use_acrylic = (preset.blur_mode == "acrylic") and enabled and not gaming_bypass and not eco_bypass
    local use_glow = preset.glow and use_acrylic
    local use_shadow = not eco_bypass
    local use_dim = not gaming_bypass

    hl.config({
        general = {
            gaps_in = preset.gaps_in,
            gaps_out = preset.gaps_out,
            border_size = preset.border_size,
            col = build_borders(is_light, palette, preset.border_style),
        },
        group = build_group(is_light, palette, not eco_bypass),
        decoration = {
            rounding = preset.rounding,
            rounding_power = preset.rounding_power,
            dim_inactive = use_dim,
            dim_strength = preset.dim_strength,
            blur = build_blur_config(use_acrylic, is_light, palette, preset),
            glow = build_glow(use_glow, is_light, palette),
            shadow = build_shadow(use_shadow, is_light, preset),
        },
    })
end

function M.apply(reload_palette, from_bypass)
    apply_internal(reload_palette, from_bypass, false)
end

function M.set_preset(id, notify)
    if type(id) ~= "string" or not PRESETS[id] then
        return nil
    end
    if not (last_preset_file_ok and last_preset_id == id) then
        if read_preset_id() == id and file_exists(PRESET_FILE) then
            last_preset_id = id
            last_preset_file_ok = true
        else
            write_preset_id(id)
        end
    end
    apply_internal(false, false, true)
    if notify then
        hl.exec_cmd("noctalia msg osd-show sparkles " .. sh_quote("Look: " .. PRESETS[id].label))
    end
    return id
end

function M.cycle_preset()
    local current = read_preset_id()
    local idx = PRESET_INDEX[current] or 1
    local next_id = PRESET_ORDER[(idx % #PRESET_ORDER) + 1]
    return M.set_preset(next_id, true)
end

function M.refresh()
    apply_internal(true, false, true)
end

function M.set_gaming_bypass(flag)
    local next_flag = (flag == true)
    if next_flag == gaming_bypass and last_apply_sig ~= nil then
        return
    end
    gaming_bypass = next_flag
    apply_internal(false, true, true)
end

function M.set_eco_bypass(flag)
    local next_flag = (flag == true)
    if next_flag == eco_bypass and last_apply_sig ~= nil then
        return
    end
    eco_bypass = next_flag
    apply_internal(false, true, true)
end

function M.toggle()
    local enabled = not M.is_enabled()
    if not enabled then
        local f = io.open(DISABLED_FILE, "w")
        if f then
            f:write("1\n")
            f:close()
        end
    else
        os.remove(DISABLED_FILE)
    end
    apply_internal(false, false, true, enabled)
    if enabled then
        hl.exec_cmd("noctalia msg osd-show sparkles 'Liquid Glass: On'")
    else
        hl.exec_cmd("noctalia msg osd-show sparkles 'Liquid Glass: Off (Kawase)'")
    end
    return enabled
end

return M
