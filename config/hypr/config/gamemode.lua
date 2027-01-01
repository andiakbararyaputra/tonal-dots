-- Event-driven Gaming Mode: activates on workspace "gaming" (or via Quick Hub toggle).
-- Sets DND + Caffeine + hides desktop widgets + applies adaptive power profile,
-- then restores prior DND/caffeine/widgets/profile on exit without blocking Hyprland.

local RUNTIME_DIR            = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local ACTIVE_FILE            = RUNTIME_DIR .. "/tonal-gamemode-active"
local META_FILE              = RUNTIME_DIR .. "/tonal-gamemode-meta"
local ECO_FILE               = RUNTIME_DIR .. "/tonal-eco-active"
local XWAYLAND_DISABLED_FILE = RUNTIME_DIR .. "/tonal-xwayland-disabled"
local PREV_DND_FILE          = RUNTIME_DIR .. "/tonal-gamemode-prev-dnd"
local STATUS_PAYLOAD_FILE    = RUNTIME_DIR .. "/tonal-status-payload"
local CAFFEINE_FILE          = RUNTIME_DIR .. "/tonal-caffeine-active"
local PREV_CAFFEINE_FILE     = RUNTIME_DIR .. "/tonal-gamemode-prev-caffeine"
local POWER_HOOK             = (os.getenv("HOME") or "") .. "/.config/noctalia/hooks/power-profile.sh"
local STATUS_HOOK            = (os.getenv("HOME") or "") .. "/.config/noctalia/hooks/sync-status.sh"
local LEAVE_FALLBACK_MS      = 1500

local M = {}
local active = false
local manual_mode = false
local leaving = false
local leave_gen = 0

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

local function sh_quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function is_eco_active()
    local eco = package.loaded["config.ecomode"]
    if type(eco) == "table" and type(eco.is_active) == "function" then
        return eco.is_active()
    end
    return file_exists(ECO_FILE)
end

local function cancel_sync_timer()
    if M.sync_timer then
        M.sync_timer:set_enabled(false)
        M.sync_timer = nil
    end
end

function M.enter(manual, notify)
    if active then
        if manual then
            manual_mode = true
            write_state()
        end
        return
    end
    leave_gen = leave_gen + 1
    leaving = false
    cancel_sync_timer()
    active = true
    manual_mode = (manual == true)
    write_state()
    local dc = package.loaded["config.deskclock"]
    if type(dc) == "table" and type(dc.set_mode_hidden) == "function" then
        dc.set_mode_hidden(true)
    end
    -- Set gaming bypass before leaving Eco Mode so glass.set_eco_bypass(false) never
    -- flashes Acrylic/glow/dim_inactive on for a frame while entering Gaming Mode.
    local glass = get_module("config.glass")
    if glass and type(glass.set_gaming_bypass) == "function" then
        glass.set_gaming_bypass(true)
    end
    -- Leave Eco Mode after writing tonal-gamemode-active so gaming gets full refresh/perf
    -- and Eco Mode does not race desktop-widgets-show.
    local eco = get_module("config.ecomode")
    if eco and type(eco.is_active) == "function" and eco.is_active() then
        eco.leave(false)
    end
    local prev_caffeine = file_exists(CAFFEINE_FILE) and "1" or "0"
    local cf_prev = io.open(PREV_CAFFEINE_FILE, "w")
    if cf_prev then
        cf_prev:write(prev_caffeine, "\n")
        cf_prev:close()
    end
    local cf = io.open(CAFFEINE_FILE, "w")
    if cf then
        cf:write("1\n")
        cf:close()
    end
    local xwayland_cmd = file_exists(XWAYLAND_DISABLED_FILE) and "hyprctl reload >/dev/null 2>&1; " or ""
    local notify_cmd = notify and "noctalia msg osd-show device-gamepad-2 'Gaming Mode: On' & " or ""
    hl.exec_cmd(string.format(
        "sh -c %s >/dev/null 2>&1",
        sh_quote(
            xwayland_cmd ..
            "prev=''; " ..
            "if [ -r " .. sh_quote(STATUS_PAYLOAD_FILE) .. " ]; then " ..
            "  IFS= read -r _p < " .. sh_quote(STATUS_PAYLOAD_FILE) .. " 2>/dev/null || _p=''; " ..
            "  case \",$_p,\" in *,dnd=1,*) prev=on ;; *,dnd=0,*) prev=off ;; esac; " ..
            "fi; " ..
            "if [ -z \"$prev\" ]; then " ..
            "  prev=$(noctalia msg notification-dnd-status 2>/dev/null); " ..
            "  set -- $prev; prev=${1:-off}; " ..
            "  [ \"$prev\" = on ] || prev=off; " ..
            "fi; " ..
            "printf '%s\\n' \"$prev\" > " .. sh_quote(PREV_DND_FILE) .. "; " ..
            notify_cmd ..
            "noctalia msg notification-dnd-set on & " ..
            "noctalia msg caffeine-enable & " ..
            "noctalia msg desktop-widgets-hide & " ..
            sh_quote(POWER_HOOK) .. " & " ..
            "wait; " ..
            "TONAL_KNOWN_DND=1 " .. sh_quote(STATUS_HOOK)
        )
    ))
end

function M.finish_leave(gen)
    if gen ~= nil and gen ~= leave_gen then return end
    cancel_sync_timer()
    leaving = false
    if active or file_exists(ACTIVE_FILE) or is_eco_active() then
        return
    end
    local dc = get_module("config.deskclock")
    if dc and type(dc.sync) == "function" then
        dc.sync(true)
    end
end

function M.leave(notify)
    if not active then return end
    active = false
    manual_mode = false
    leaving = true
    leave_gen = leave_gen + 1
    local gen = leave_gen
    os.remove(ACTIVE_FILE)
    os.remove(META_FILE)
    local glass = get_module("config.glass")
    if glass and type(glass.set_gaming_bypass) == "function" then
        glass.set_gaming_bypass(false)
    end
    local restore_caffeine = true
    local cf_prev = io.open(PREV_CAFFEINE_FILE, "r")
    if cf_prev then
        local v = (cf_prev:read("*l") or ""):match("^%s*(.-)%s*$")
        cf_prev:close()
        os.remove(PREV_CAFFEINE_FILE)
        if v == "1" then
            restore_caffeine = false
        end
    end
    local caffeine_cmd = ""
    if restore_caffeine then
        os.remove(CAFFEINE_FILE)
        caffeine_cmd = "noctalia msg caffeine-disable & "
    end
    local finish_lua = string.format(
        'local gm = package.loaded["config.gamemode"]; if gm and gm.finish_leave then gm.finish_leave(%d) else local dc = package.loaded["config.deskclock"]; if dc and dc.sync then dc.sync(true) end end',
        gen
    )
    local finish_cmd = "; hyprctl eval " .. sh_quote(finish_lua)
    local notify_cmd = notify and "noctalia msg osd-show device-gamepad-2 'Gaming Mode: Off' & " or ""
    local xwayland_cmd = file_exists(XWAYLAND_DISABLED_FILE) and "; hyprctl reload >/dev/null 2>&1; pkill -INT -x Xwayland 2>/dev/null || true" or ""
    hl.exec_cmd(string.format(
        "sh -c %s >/dev/null 2>&1",
        sh_quote(
            "prev=off; " ..
            "if [ -r " .. sh_quote(PREV_DND_FILE) .. " ]; then " ..
            "  IFS= read -r p < " .. sh_quote(PREV_DND_FILE) .. " 2>/dev/null || p=''; " ..
            "  set -- $p; p=${1:-}; " ..
            "  [ \"$p\" = on ] && prev=on; " ..
            "  rm -f " .. sh_quote(PREV_DND_FILE) .. "; " ..
            "fi; " ..
            "noctalia msg notification-dnd-set \"$prev\" & " ..
            caffeine_cmd ..
            notify_cmd ..
            sh_quote(POWER_HOOK) .. " & " ..
            "wait; " ..
            "dnd_flag=0; [ \"$prev\" = on ] && dnd_flag=1; " ..
            "TONAL_KNOWN_DND=\"$dnd_flag\" " .. sh_quote(STATUS_HOOK) ..
            finish_cmd ..
            xwayland_cmd
        )
    ))
    -- Safety fallback in case hyprctl eval in the shell fails to run finish_leave.
    cancel_sync_timer()
    M.sync_timer = hl.timer(function()
        M.sync_timer = nil
        M.finish_leave(gen)
    end, { timeout = LEAVE_FALLBACK_MS, type = "oneshot" })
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

function M.is_leaving()
    return leaving
end

read_meta()

hl.on("workspace.active", function(ws)
    if not ws or ws.special then return end
    local name = ws.name or ""
    if name:sub(1, 5) == "name:" then
        name = name:sub(6)
    end
    if name == "gaming" then
        if not active then M.enter(false, false) end
    elseif active and not manual_mode then
        M.leave(false)
    end
end)

return M
