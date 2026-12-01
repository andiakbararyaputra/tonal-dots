-- Event-driven Gaming Mode: activates on workspace "gaming" (or via Quick Hub toggle).
-- Sets DND + Caffeine + hides desktop widgets + applies adaptive power profile,
-- then restores prior DND/caffeine/widgets/profile on exit without blocking Hyprland.

local RUNTIME_DIR   = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local ACTIVE_FILE   = RUNTIME_DIR .. "/tonal-gamemode-active"
local META_FILE     = RUNTIME_DIR .. "/tonal-gamemode-meta"
local PREV_DND_FILE = RUNTIME_DIR .. "/tonal-gamemode-prev-dnd"
local POWER_HOOK    = (os.getenv("HOME") or "") .. "/.config/noctalia/hooks/power-profile.sh"

local M = {}
local active = false
local manual_mode = false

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
        return
    end
    local f = io.open(META_FILE, "r")
    if not f then return end
    for line in f:lines() do
        local k, v = line:match("^([^=]+)=(.*)$")
        if k == "manual" then
            manual_mode = (v == "true")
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
        m:close()
    end
end

local function sh_quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

function M.enter(manual, notify)
    if active then
        if manual then
            manual_mode = true
            write_state()
        end
        return
    end
    active = true
    manual_mode = (manual == true)
    write_state()
    local ok, glass = pcall(require, "config.glass")
    if ok then
        glass.set_gaming_bypass(true)
    end
    local notify_cmd = notify and "noctalia msg notification-show 'Gaming Mode' 'Enabled'; " or ""
    hl.exec_cmd(string.format(
        "sh -c %s >/dev/null 2>&1",
        sh_quote(
            notify_cmd ..
            "prev=$(noctalia msg notification-dnd-status 2>/dev/null | tr -d '[:space:]'); " ..
            "[ \"$prev\" = on ] || prev=off; " ..
            "printf '%s\\n' \"$prev\" > " .. sh_quote(PREV_DND_FILE) .. "; " ..
            "noctalia msg notification-dnd-set on; " ..
            "noctalia msg caffeine-enable; " ..
            "noctalia msg desktop-widgets-hide; " ..
            sh_quote(POWER_HOOK)
        )
    ))
end

function M.leave(notify)
    if not active then return end
    active = false
    manual_mode = false
    os.remove(ACTIVE_FILE)
    os.remove(META_FILE)
    local ok, glass = pcall(require, "config.glass")
    if ok then
        glass.set_gaming_bypass(false)
    end
    local notify_cmd = notify and "; noctalia msg notification-show 'Gaming Mode' 'Disabled'" or ""
    hl.exec_cmd(string.format(
        "sh -c %s >/dev/null 2>&1",
        sh_quote(
            "prev=off; " ..
            "if [ -r " .. sh_quote(PREV_DND_FILE) .. " ]; then " ..
            "  p=$(cat " .. sh_quote(PREV_DND_FILE) .. " 2>/dev/null | tr -d '[:space:]'); " ..
            "  [ \"$p\" = on ] && prev=on; " ..
            "  rm -f " .. sh_quote(PREV_DND_FILE) .. "; " ..
            "fi; " ..
            "noctalia msg notification-dnd-set \"$prev\"; " ..
            "noctalia msg caffeine-disable; " ..
            "noctalia msg desktop-widgets-show; " ..
            sh_quote(POWER_HOOK) ..
            notify_cmd
        )
    ))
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

hl.on("workspace.active", function(ws)
    if not ws or ws.special then return end
    local name = (ws.name or ""):gsub("^name:", "")
    if name == "gaming" then
        if not active then M.enter(false, false) end
    elseif active and not manual_mode then
        M.leave(false)
    end
end)

return M
