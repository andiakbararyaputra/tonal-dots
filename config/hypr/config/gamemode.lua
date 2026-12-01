-- Event-driven Gaming Mode: activates on workspace "gaming" (or via Quick Hub toggle).
-- Sets DND + Caffeine + hides desktop widgets + applies adaptive power profile,
-- then restores prior DND/caffeine/widgets/profile on exit.

local RUNTIME_DIR = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local ACTIVE_FILE = RUNTIME_DIR .. "/tonal-gamemode-active"
local META_FILE   = RUNTIME_DIR .. "/tonal-gamemode-meta"
local POWER_HOOK  = (os.getenv("HOME") or "") .. "/.config/noctalia/hooks/power-profile.sh"

local M = {}
local active = false
local manual_mode = false
local prev_dnd = "off"

local function file_exists(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

local function read_meta()
    active = file_exists(ACTIVE_FILE)
    if not active then
        manual_mode = false
        prev_dnd = "off"
        return
    end
    local f = io.open(META_FILE, "r")
    if not f then return end
    for line in f:lines() do
        local k, v = line:match("^([^=]+)=(.*)$")
        if k == "manual" then
            manual_mode = (v == "true")
        elseif k == "prev_dnd" and (v == "on" or v == "off") then
            prev_dnd = v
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
        m:write("prev_dnd=", prev_dnd, "\n")
        m:close()
    end
end

local function query_dnd()
    local p = io.popen("noctalia msg notification-dnd-status 2>/dev/null")
    if not p then return "off" end
    local out = (p:read("*l") or ""):gsub("%s+", "")
    p:close()
    return (out == "on") and "on" or "off"
end

function M.enter(manual)
    if active then
        if manual then
            manual_mode = true
            write_state()
        end
        return
    end
    active = true
    manual_mode = (manual == true)
    prev_dnd = query_dnd()
    write_state()
    local ok, glass = pcall(require, "config.glass")
    if ok then
        glass.set_gaming_bypass(true)
    end
    hl.exec_cmd(
        "sh -c 'noctalia msg notification-dnd-set on; " ..
        "noctalia msg caffeine-enable; " ..
        "noctalia msg desktop-widgets-hide; " ..
        POWER_HOOK .. "' >/dev/null 2>&1"
    )
end

function M.leave()
    if not active then return end
    local restore_dnd = prev_dnd
    active = false
    manual_mode = false
    prev_dnd = "off"
    os.remove(ACTIVE_FILE)
    os.remove(META_FILE)
    local ok, glass = pcall(require, "config.glass")
    if ok then
        glass.set_gaming_bypass(false)
    end
    hl.exec_cmd(
        "sh -c 'noctalia msg notification-dnd-set " .. restore_dnd .. "; " ..
        "noctalia msg caffeine-disable; " ..
        "noctalia msg desktop-widgets-show; " ..
        POWER_HOOK .. "' >/dev/null 2>&1"
    )
end

function M.toggle()
    if active then
        M.leave()
        hl.exec_cmd("noctalia msg notification-show 'Gaming Mode' 'Disabled'")
    else
        M.enter(true)
        hl.exec_cmd("noctalia msg notification-show 'Gaming Mode' 'Enabled'")
    end
    return active
end

function M.is_active()
    return active
end

read_meta()

hl.on("workspace.active", function(ws)
    if not ws or ws.special then return end
    local name = (ws.name or ""):gsub("^name:", "")
    if name == "gaming" then
        if not active then M.enter(false) end
    elseif active and not manual_mode then
        M.leave()
    end
end)

return M
