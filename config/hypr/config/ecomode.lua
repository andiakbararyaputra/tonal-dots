-- Event-driven Eco Mode: conservative battery efficiency (48Hz + Kawase + no shadow/glow +
-- tighter animations + hidden desktop widgets). Activates on power-saver (<=20% or manual)
-- or via manual toggle (SUPER+ALT+E / Quick Hub), preserving full 60Hz + Liquid Glass above 20%.

local RUNTIME_DIR   = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local ACTIVE_FILE   = RUNTIME_DIR .. "/tonal-eco-active"
local META_FILE     = RUNTIME_DIR .. "/tonal-eco-meta"
local GAMEMODE_FILE = RUNTIME_DIR .. "/tonal-gamemode-active"
local STATUS_HOOK   = (os.getenv("HOME") or "") .. "/.config/noctalia/hooks/sync-status.sh"

local ECO_OUTPUT = "eDP-1"
local ECO_MODE   = "1920x1080@48.03"
local DEFAULT_HZ = "60.02"

local M = {}
local active = false
local manual_mode = false
local prev_hz = nil
local prev_scale = nil

local function file_exists(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

local function sh_quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function format_scale(scale)
    local n = tonumber(scale)
    if not n or n <= 0 then
        return "1.5"
    end
    return string.format("%.4g", n)
end

local function read_meta()
    active = file_exists(ACTIVE_FILE)
    if not active then
        manual_mode = false
        prev_hz = nil
        prev_scale = nil
        return
    end
    local f = io.open(META_FILE, "r")
    if not f then return end
    for line in f:lines() do
        local k, v = line:match("^([^=]+)=(.*)$")
        if k == "manual" then
            manual_mode = (v == "true")
        elseif k == "prev_hz" and v ~= "" then
            prev_hz = v
        elseif k == "prev_scale" and v ~= "" then
            prev_scale = tonumber(v) or v
        end
    end
    f:close()
end

local function write_state()
    local f = io.open(ACTIVE_FILE, "w")
    if f then
        f:write("1\n")
        f:close()
    end
    local m = io.open(META_FILE, "w")
    if m then
        m:write("manual=", tostring(manual_mode), "\n")
        if prev_hz then
            m:write("prev_hz=", tostring(prev_hz), "\n")
        end
        if prev_scale then
            m:write("prev_scale=", format_scale(prev_scale), "\n")
        end
        m:close()
    end
end

local function find_edp1()
    for _, m in ipairs(hl.get_monitors() or {}) do
        if m.name == ECO_OUTPUT then
            return m
        end
    end
    return nil
end

local function get_module(name)
    local mod = package.loaded[name]
    if type(mod) == "table" then
        return mod
    end
    local ok, loaded = pcall(require, name)
    if ok and type(loaded) == "table" then
        return loaded
    end
    return nil
end

local function apply_eco_animations()
    local anim = get_module("config.animations")
    if anim and type(anim.apply_eco) == "function" then
        anim.apply_eco()
    end
end

local function apply_default_animations()
    local anim = get_module("config.animations")
    if anim and type(anim.apply_default) == "function" then
        anim.apply_default()
    end
end

local function set_glass_bypass(flag)
    local glass = get_module("config.glass")
    if glass and type(glass.set_eco_bypass) == "function" then
        glass.set_eco_bypass(flag)
    end
end

function M.enter(manual, notify)
    if active then
        if manual and not manual_mode then
            manual_mode = true
            write_state()
        end
        return
    end

    active = true
    manual_mode = (manual == true)
    prev_hz = nil
    prev_scale = nil

    local monitor_cmd = ""
    local edp = find_edp1()
    if edp and edp.enabled ~= false and (edp.refresh_rate or 0) > 54 then
        prev_hz = string.format("%.2f", edp.refresh_rate)
        prev_scale = edp.scale or 1.5
        local spec = string.format("%s,%s,auto,%s", ECO_OUTPUT, ECO_MODE, format_scale(prev_scale))
        monitor_cmd = "hyprctl keyword monitor " .. sh_quote(spec) .. "; "
    end

    write_state()
    set_glass_bypass(true)
    apply_eco_animations()

    local notify_cmd = notify and "noctalia msg osd-show leaf 'Eco Mode: On'; " or ""
    hl.exec_cmd(string.format(
        "sh -c %s >/dev/null 2>&1",
        sh_quote(
            monitor_cmd ..
            "noctalia msg desktop-widgets-hide; " ..
            sh_quote(STATUS_HOOK) .. "; " ..
            notify_cmd ..
            ":"
        )
    ))
end

function M.leave(notify)
    if not active then return end

    local restore_hz = prev_hz
    local restore_scale = prev_scale

    active = false
    manual_mode = false
    prev_hz = nil
    prev_scale = nil
    os.remove(ACTIVE_FILE)
    os.remove(META_FILE)

    local monitor_cmd = ""
    if restore_hz and restore_hz ~= "" then
        local hz = tonumber(restore_hz)
        local target_hz = (hz and hz > 54) and string.format("%.2f", hz) or DEFAULT_HZ
        local spec = string.format("%s,1920x1080@%s,auto,%s", ECO_OUTPUT, target_hz, format_scale(restore_scale))
        monitor_cmd = "hyprctl keyword monitor " .. sh_quote(spec) .. "; "
    end

    set_glass_bypass(false)
    apply_default_animations()

    local in_gaming = file_exists(GAMEMODE_FILE)
    local notify_cmd = notify and "noctalia msg osd-show leaf 'Eco Mode: Off'; " or ""
    hl.exec_cmd(string.format(
        "sh -c %s >/dev/null 2>&1",
        sh_quote(
            monitor_cmd ..
            sh_quote(STATUS_HOOK) .. "; " ..
            notify_cmd ..
            ":"
        )
    ))

    if not in_gaming then
        if M.sync_timer then M.sync_timer:set_enabled(false) end
        M.sync_timer = hl.timer(function()
            M.sync_timer = nil
            if file_exists(GAMEMODE_FILE) or active then return end
            local dc = get_module("config.deskclock")
            if dc then
                if type(dc.sync) == "function" then
                    dc.sync(true)
                end
            else
                hl.exec_cmd("noctalia msg desktop-widgets-show")
            end
        end, { timeout = 250, type = "oneshot" })
    end
end

function M.sync_from_power(profile)
    if profile ~= "power-saver" then
        if active and not manual_mode then
            M.leave(false)
        end
        return
    end
    if active then return end

    local gm_active = file_exists(GAMEMODE_FILE)
    if not gm_active then
        local gm = get_module("config.gamemode")
        if gm and type(gm.is_active) == "function" then
            gm_active = gm.is_active()
        end
    end

    if not gm_active then
        M.enter(false, false)
    end
end

function M.toggle()
    if active then
        M.leave(true)
    else
        M.enter(true, true)
    end
    return active
end

function M.is_active()
    return active
end

read_meta()

-- Preserve Eco visual/refresh state across config reloads.
if active then
    apply_eco_animations()
    if prev_hz then
        hl.monitor({
            output   = ECO_OUTPUT,
            mode     = ECO_MODE,
            position = "auto",
            scale    = format_scale(prev_scale),
        })
    end
end

return M
