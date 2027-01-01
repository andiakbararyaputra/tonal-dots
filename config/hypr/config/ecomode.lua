-- Event-driven Eco Mode: conservative battery efficiency (48Hz + Kawase + no shadow/glow +
-- tighter animations + hidden desktop widgets). Activates on power-saver (<=35% or manual)
-- or via manual toggle (SUPER+ALT+E / Quick Hub), preserving full 60Hz + Liquid Glass above 35%.

local RUNTIME_DIR   = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local ACTIVE_FILE   = RUNTIME_DIR .. "/tonal-eco-active"
local META_FILE     = RUNTIME_DIR .. "/tonal-eco-meta"
local GAMEMODE_FILE = RUNTIME_DIR .. "/tonal-gamemode-active"
local STATUS_HOOK   = (os.getenv("HOME") or "") .. "/.config/noctalia/hooks/sync-status.sh"

local ECO_OUTPUT      = "eDP-1"
local LOW_HZ_LIMIT    = 54
local FALLBACK_WIDTH  = 1920
local FALLBACK_HEIGHT = 1080
local FALLBACK_ECO_HZ = "48.03"
local DEFAULT_HZ      = "60.02"

local M = {}
local active = false
local manual_mode = false
local prev_width = nil
local prev_height = nil
local prev_hz = nil
local prev_pos = nil
local prev_scale = nil
local prev_transform = nil
local eco_mode = nil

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

local function format_pos(x, y)
    local nx, ny = tonumber(x), tonumber(y)
    if nx and ny then
        return string.format("%dx%d", math.floor(nx + 0.5), math.floor(ny + 0.5))
    end
    return "auto"
end

local function format_mode(w, h, hz)
    local nw, nh = tonumber(w), tonumber(h)
    if not (nw and nw > 0 and nh and nh > 0) then
        nw, nh = FALLBACK_WIDTH, FALLBACK_HEIGHT
    end
    return string.format("%dx%d@%s", math.floor(nw + 0.5), math.floor(nh + 0.5), tostring(hz))
end

local function build_monitor_spec(mode, pos, scale, transform)
    local p = (pos and pos ~= "") and pos or "auto"
    local spec = string.format("%s,%s,%s,%s", ECO_OUTPUT, mode, p, format_scale(scale))
    if transform and transform ~= 0 then
        spec = spec .. ",transform," .. tostring(transform)
    end
    return spec
end

local function parse_mode_entry(entry)
    local t = type(entry)
    if t == "table" then
        local mw = tonumber(entry.width)
        local mh = tonumber(entry.height)
        local mhz = tonumber(entry.refresh_rate)
        if mw and mh and mhz then
            return math.floor(mw + 0.5), math.floor(mh + 0.5), mhz
        end
    elseif t == "string" then
        local mw, mh, mhz = entry:match("^(%d+)x(%d+)@([%d%.]+)")
        if mw and mh and mhz then
            return tonumber(mw), tonumber(mh), tonumber(mhz)
        end
    end
    return nil, nil, nil
end

local function pick_eco_mode(edp, width, height, cur_hz)
    local modes = edp.available_modes
    if type(modes) == "table" and #modes > 0 then
        local best_eco = nil
        local best_low = nil
        local best_lower = nil
        for i = 1, #modes do
            local mw, mh, mhz = parse_mode_entry(modes[i])
            if mw == width and mh == height and mhz and mhz > 0 and mhz < cur_hz - 1 then
                if mhz <= LOW_HZ_LIMIT then
                    if mhz >= 40 then
                        if not best_eco or mhz > best_eco then
                            best_eco = mhz
                        end
                    else
                        if not best_low or mhz > best_low then
                            best_low = mhz
                        end
                    end
                else
                    if not best_lower or mhz < best_lower then
                        best_lower = mhz
                    end
                end
            end
        end
        local chosen = best_eco or best_low or best_lower
        if chosen then
            return format_mode(width, height, string.format("%.2f", chosen))
        end
        return nil
    end
    return format_mode(width, height, FALLBACK_ECO_HZ)
end

local function clear_saved_monitor()
    prev_width = nil
    prev_height = nil
    prev_hz = nil
    prev_pos = nil
    prev_scale = nil
    prev_transform = nil
    eco_mode = nil
end

local function read_meta()
    active = file_exists(ACTIVE_FILE)
    if not active then
        manual_mode = false
        clear_saved_monitor()
        return
    end
    clear_saved_monitor()
    local f = io.open(META_FILE, "r")
    if not f then return end
    for line in f:lines() do
        local k, v = line:match("^([^=]+)=(.*)$")
        if k == "manual" then
            manual_mode = (v == "true")
        elseif k == "prev_width" and v ~= "" then
            prev_width = tonumber(v)
        elseif k == "prev_height" and v ~= "" then
            prev_height = tonumber(v)
        elseif k == "prev_hz" and v ~= "" then
            prev_hz = v
        elseif k == "prev_pos" and v ~= "" then
            prev_pos = v
        elseif k == "prev_scale" and v ~= "" then
            prev_scale = tonumber(v) or v
        elseif k == "prev_transform" and v ~= "" then
            prev_transform = tonumber(v)
        elseif k == "eco_mode" and v ~= "" then
            eco_mode = v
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
        if prev_width then
            m:write("prev_width=", tostring(prev_width), "\n")
        end
        if prev_height then
            m:write("prev_height=", tostring(prev_height), "\n")
        end
        if prev_hz then
            m:write("prev_hz=", tostring(prev_hz), "\n")
        end
        if prev_pos then
            m:write("prev_pos=", tostring(prev_pos), "\n")
        end
        if prev_scale then
            m:write("prev_scale=", format_scale(prev_scale), "\n")
        end
        if prev_transform and prev_transform ~= 0 then
            m:write("prev_transform=", tostring(prev_transform), "\n")
        end
        if eco_mode then
            m:write("eco_mode=", tostring(eco_mode), "\n")
        end
        m:close()
    end
end

local function find_edp1()
    if type(hl.get_monitor) == "function" then
        local m = hl.get_monitor(ECO_OUTPUT)
        if m then return m end
    end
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

local function is_gamemode_active()
    local gm = package.loaded["config.gamemode"]
    if type(gm) == "table" and type(gm.is_active) == "function" then
        return gm.is_active()
    end
    return file_exists(GAMEMODE_FILE)
end

local function is_gamemode_busy()
    if is_gamemode_active() then
        return true
    end
    local gm = package.loaded["config.gamemode"]
    if type(gm) == "table" and type(gm.is_leaving) == "function" and gm.is_leaving() then
        return true
    end
    return false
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

    if M.sync_timer then
        M.sync_timer:set_enabled(false)
        M.sync_timer = nil
    end

    active = true
    manual_mode = (manual == true)
    clear_saved_monitor()

    local monitor_cmd = ""
    local edp = find_edp1()
    if edp and edp.enabled ~= false and (edp.refresh_rate or 0) > LOW_HZ_LIMIT then
        local w = math.floor((tonumber(edp.width) or FALLBACK_WIDTH) + 0.5)
        local h = math.floor((tonumber(edp.height) or FALLBACK_HEIGHT) + 0.5)
        local target_eco = pick_eco_mode(edp, w, h, edp.refresh_rate)
        if target_eco then
            prev_width = w
            prev_height = h
            prev_hz = string.format("%.2f", edp.refresh_rate)
            prev_pos = format_pos(edp.x, edp.y)
            prev_scale = edp.scale or 1.5
            prev_transform = tonumber(edp.transform) or 0
            eco_mode = target_eco
            local spec = build_monitor_spec(eco_mode, prev_pos, prev_scale, prev_transform)
            monitor_cmd = "hyprctl keyword monitor " .. sh_quote(spec) .. "; "
        end
    end

    write_state()
    local dc = package.loaded["config.deskclock"]
    if type(dc) == "table" and type(dc.set_mode_hidden) == "function" then
        dc.set_mode_hidden(true)
    end
    set_glass_bypass(true)
    apply_eco_animations()

    local known_lowhz = ""
    if monitor_cmd ~= "" and eco_mode then
        local target_hz = tonumber(eco_mode:match("@([%d%.]+)$"))
        if target_hz and target_hz < LOW_HZ_LIMIT then
            known_lowhz = "TONAL_KNOWN_LOWHZ=1 "
        end
    end
    local notify_cmd = notify and "noctalia msg osd-show leaf 'Eco Mode: On' & " or ""
    hl.exec_cmd(string.format(
        "sh -c %s >/dev/null 2>&1",
        sh_quote(
            monitor_cmd ..
            "noctalia msg desktop-widgets-hide & " ..
            notify_cmd ..
            known_lowhz .. sh_quote(STATUS_HOOK) .. " & " ..
            "wait"
        )
    ))
end

function M.leave(notify)
    if not active then return end

    local restore_width = prev_width
    local restore_height = prev_height
    local restore_hz = prev_hz
    local restore_pos = prev_pos
    local restore_scale = prev_scale
    local restore_transform = prev_transform

    active = false
    manual_mode = false
    clear_saved_monitor()
    os.remove(ACTIVE_FILE)
    os.remove(META_FILE)

    local monitor_cmd = ""
    if restore_hz and restore_hz ~= "" then
        local hz = tonumber(restore_hz)
        local target_hz = (hz and hz > 0) and string.format("%.2f", hz) or DEFAULT_HZ
        if not (restore_width and restore_height) then
            local edp = find_edp1()
            if edp and edp.width and edp.height then
                restore_width = edp.width
                restore_height = edp.height
            end
        end
        local mode = format_mode(restore_width, restore_height, target_hz)
        local spec = build_monitor_spec(mode, restore_pos, restore_scale, restore_transform)
        monitor_cmd = "hyprctl keyword monitor " .. sh_quote(spec) .. "; "
    end

    set_glass_bypass(false)
    apply_default_animations()

    local in_gaming = is_gamemode_busy()
    local known_lowhz = (monitor_cmd ~= "") and "TONAL_KNOWN_LOWHZ=0 " or ""
    local notify_cmd = notify and "noctalia msg osd-show leaf 'Eco Mode: Off' & " or ""
    hl.exec_cmd(string.format(
        "sh -c %s >/dev/null 2>&1",
        sh_quote(
            monitor_cmd ..
            notify_cmd ..
            known_lowhz .. sh_quote(STATUS_HOOK) .. " & " ..
            "wait"
        )
    ))

    if not in_gaming then
        if M.sync_timer then M.sync_timer:set_enabled(false) end
        M.sync_timer = hl.timer(function()
            M.sync_timer = nil
            if active or is_gamemode_busy() then return end
            local dc = get_module("config.deskclock")
            if dc and type(dc.sync) == "function" then
                dc.sync(true)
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

    if not is_gamemode_active() then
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
        local reload_mode = eco_mode or format_mode(prev_width, prev_height, FALLBACK_ECO_HZ)
        local mon_spec = {
            output   = ECO_OUTPUT,
            mode     = reload_mode,
            position = (prev_pos and prev_pos ~= "") and prev_pos or "auto",
            scale    = format_scale(prev_scale),
        }
        if prev_transform and prev_transform ~= 0 then
            mon_spec.transform = prev_transform
        end
        hl.monitor(mon_spec)
    end
end

return M
