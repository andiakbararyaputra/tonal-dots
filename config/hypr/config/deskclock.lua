-- Native Hyprland Lua Desk Clock overlap detector.
-- Replaces socat + periodic hyprctl polling in Noctalia's deskclock:barswap service.
-- Evaluates window overlap in-process and only invokes Noctalia IPC when covered state changes.

local DEBOUNCE_MS = 60
local FLOAT_FAST_MS = 1500
local FLOAT_MED_MS = 4000
local FLOAT_SLOW_MS = 10000
local GAMEMODE_FILE = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/tonal-gamemode-active"
local ECO_FILE      = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/tonal-eco-active"

local GLASS_PATTERNS = {
    "^kitty$",
    "^foot$",
    "^ghostty$",
    "^[Kk]onsole$",
    "^[Aa]lacritty$",
    "^gnome%-terminal$",
    "^xfce[0-9]?%-terminal$",
    "^org%.kde%.dolphin$",
    "^org%.kde%.ark$",
    "^kvantummanager$",
    "^qt[56]ct$",
    "^org%.gnome%.TextEditor$",
    "^org%.gnome%.Calculator$",
    "^org%.gnome%.Nautilus$",
    "^nwg%-look$",
    "^org%.pulseaudio%.pavucontrol$",
    "^blueman%-manager$",
    "^nm%-connection%-editor$",
    "^[Xx]dg%-desktop%-portal%-gtk$",
    "^noctalia%.Noctalia$",
    "^dev%.noctalia%.Noctalia$",
    "^noctalia%.Noctalia%.Settings$",
    "^dev%.noctalia%.Noctalia%.Settings$",
}

local DEFAULT_RECTS = {
    ["eDP-1"] = { x = 640 - 460 / 2, y = 224 - 248 / 2, w = 460, h = 248, pw = 1280, ph = 720 },
    ["HDMI-A-2"] = { x = 1920 - 920 / 2, y = 650 - 480 / 2, w = 920, h = 480, pw = 3840, ph = 2160 },
}

local M = {}
local rects = {}
local alerted_ws = {}
local unread_keys = {}
local last_payload = nil
local last_badge_payload = nil
local debounce_timer = nil
local float_timer = nil
local last_float_sig = nil
local stationary_ticks = 0
local occluded_hidden = false
local mode_hidden = false

local function parse_toml_rects(path)
    local f = io.open(path, "r")
    if not f then return {} end

    local widgets = {}
    local cur = nil
    for raw in f:lines() do
        local line = raw:match("^%s*(.-)%s*$")
        if line ~= "" and line:sub(1, 1) ~= "#" then
            local sec = line:match("^%[(.+)%]$")
            if sec then
                local id = sec:match("^desktop_widgets%.widget%.([^%.]+)$")
                if id then
                    cur = widgets[id] or {}
                    widgets[id] = cur
                else
                    cur = nil
                end
            elseif cur then
                local k, v = line:match("^([%w_]+)%s*=%s*(.+)$")
                if k and v then
                    local str = v:match('^"(.-)"$')
                    if str ~= nil then
                        cur[k] = str
                    else
                        local num = tonumber(v)
                        if num ~= nil then
                            cur[k] = num
                        end
                    end
                end
            end
        end
    end
    f:close()

    local out = {}
    for _, w in pairs(widgets) do
        if w.type == "andiakbar/deskclock:clock" and type(w.output) == "string" then
            local bw, bh = w.box_width or 0, w.box_height or 0
            local pw, ph = w.placement_width, w.placement_height
            if bw > 0 and bh > 0 and not (pw and pw < bw) and not (ph and ph < bh) then
                out[w.output] = {
                    x = (w.cx or 0) - bw / 2,
                    y = (w.cy or 0) - bh / 2,
                    w = bw,
                    h = bh,
                    pw = pw,
                    ph = ph,
                }
            end
        end
    end
    return out
end

local function load_rects()
    local home = os.getenv("HOME") or ""
    local state_home = os.getenv("XDG_STATE_HOME") or (home .. "/.local/state")
    local config_home = os.getenv("XDG_CONFIG_HOME") or (home .. "/.config")

    local merged = {}
    for out, r in pairs(DEFAULT_RECTS) do
        merged[out] = r
    end
    for out, r in pairs(parse_toml_rects(config_home .. "/noctalia/config.toml")) do
        merged[out] = r
    end
    for out, r in pairs(parse_toml_rects(state_home .. "/noctalia/settings.toml")) do
        merged[out] = r
    end
    rects = merged
end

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

local function norm_app(s)
    local clean = tostring(s or ""):lower():gsub("%.desktop$", "")
    return (clean:gsub("[^%w]", ""))
end

local function win_matches_target(win, target)
    local nt = norm_app(target)
    if nt == "" then return false end
    for _, field in ipairs({ win.class, win.initial_class }) do
        local nf = norm_app(field)
        if nf ~= "" then
            if nf == nt then return true end
            if #nt >= 3 and nf:find(nt, 1, true) then return true end
            if #nf >= 3 and nt:find(nf, 1, true) then return true end
        end
    end
    return false
end

local function matches_app(win, key, name)
    if type(win) ~= "table" then return false end
    if key and key ~= "" and win_matches_target(win, key) then return true end
    if name and name ~= "" and win_matches_target(win, name) then return true end
    return false
end

local function is_glass_window(w)
    local cls = w and w.class
    if type(cls) ~= "string" or cls == "" then return false end
    for _, pat in ipairs(GLASS_PATTERNS) do
        if cls:match(pat) then return true end
    end
    return false
end

local function overlaps(w, r)
    local at, sz = w.at, w.size
    if type(at) ~= "table" or type(sz) ~= "table" then return false end
    local x, y = at.x, at.y
    local ww, wh = sz.x, sz.y
    if not x or not y or not ww or not wh then return false end
    return x < r.x + r.w and x + ww > r.x and y < r.y + r.h and y + wh > r.y
end

local evaluate

local function update_float_watcher(has_floating, float_sig, from_timer)
    if not has_floating then
        if float_timer then
            float_timer:set_enabled(false)
            float_timer = nil
        end
        last_float_sig = nil
        stationary_ticks = 0
        return
    end

    local delay
    if not from_timer or float_sig ~= last_float_sig then
        last_float_sig = float_sig
        stationary_ticks = 0
        delay = FLOAT_FAST_MS
    else
        stationary_ticks = stationary_ticks + 1
        delay = (stationary_ticks == 1) and FLOAT_MED_MS or FLOAT_SLOW_MS
    end

    if float_timer then
        float_timer:set_enabled(false)
    end
    float_timer = hl.timer(function()
        float_timer = nil
        evaluate(false, true)
    end, { timeout = delay, type = "oneshot" })
end

evaluate = function(force, from_timer)
    local monitors = hl.get_monitors() or {}
    local windows = hl.get_windows() or {}
    local entries = {}
    local float_entries = {}
    local has_floating = false
    local active_monitors = 0
    local all_opaque_occluded = true

    for _, m in ipairs(monitors) do
        local name = m.name
        if name and name ~= "" then
            active_monitors = active_monitors + 1
            local rect = rects[name]
            local hit = true
            local visible = {}
            local active_ws = m.active_workspace
            if active_ws and active_ws.id ~= nil then
                visible[active_ws.id] = true
            end
            local special_ws = m.active_special_workspace
            if special_ws and special_ws.id ~= nil then
                visible[special_ws.id] = true
            end

            local has_fullscreen_opaque = false
            local tiled_opaque = 0
            local tiled_glass = 0

            local abs = nil
            if rect then
                local scale = (m.scale and m.scale > 0) and m.scale or 1
                local mw = (m.width or 0) / scale
                local mh = (m.height or 0) / scale
                local sx, sy = 1, 1
                if rect.pw and rect.pw > 0 and rect.ph and rect.ph > 0 and mw > 0 and mh > 0 then
                    if math.abs(rect.pw - mw) > 4 or math.abs(rect.ph - mh) > 4 then
                        sx = mw / rect.pw
                        sy = mh / rect.ph
                    end
                end

                abs = {
                    x = rect.x * sx + (m.x or 0),
                    y = rect.y * sy + (m.y or 0),
                    w = rect.w * sx,
                    h = rect.h * sy,
                }
                hit = false
            end

            for _, w in ipairs(windows) do
                local ws = w.workspace
                if w.mapped and not w.hidden and ws and ws.id ~= nil and visible[ws.id] then
                    if w.floating and not w.pinned then
                        has_floating = true
                        local at, sz = w.at, w.size
                        local ax = type(at) == "table" and at.x or 0
                        local ay = type(at) == "table" and at.y or 0
                        local sx = type(sz) == "table" and sz.x or 0
                        local sy = type(sz) == "table" and sz.y or 0
                        table.insert(float_entries, string.format("%s:%d,%d,%d,%d", tostring(w.address), ax, ay, sx, sy))
                    end
                    if abs and overlaps(w, abs) then
                        hit = true
                    end
                    if w.fullscreen == 2 and not is_glass_window(w) then
                        has_fullscreen_opaque = true
                    elseif not w.floating and not w.pinned then
                        if is_glass_window(w) then
                            tiled_glass = tiled_glass + 1
                        else
                            tiled_opaque = tiled_opaque + 1
                        end
                    end
                end
            end

            if not (has_fullscreen_opaque or (tiled_opaque > 0 and tiled_glass == 0)) then
                all_opaque_occluded = false
            end
            table.insert(entries, name .. "=" .. (hit and "1" or "0"))
        end
    end

    if active_monitors == 0 then
        all_opaque_occluded = false
    end

    if file_exists(GAMEMODE_FILE) or file_exists(ECO_FILE) then
        occluded_hidden = false
        mode_hidden = true
    elseif all_opaque_occluded and not occluded_hidden then
        occluded_hidden = true
        mode_hidden = false
        hl.exec_cmd("noctalia msg desktop-widgets-hide")
    elseif not all_opaque_occluded and (occluded_hidden or mode_hidden or force == true) then
        occluded_hidden = false
        mode_hidden = false
        hl.exec_cmd("noctalia msg desktop-widgets-show")
    end

    table.sort(entries)
    table.sort(float_entries)
    local payload = table.concat(entries, ",")
    local float_sig = table.concat(float_entries, ";")
    update_float_watcher(has_floating, float_sig, from_timer == true)

    if payload ~= "" and (force == true or payload ~= last_payload) then
        last_payload = payload
        hl.exec_cmd("noctalia msg plugin andiakbar/deskclock:barswap all set:" .. payload)
    end
    M.sync_badges(force)
end

local function schedule_eval()
    if debounce_timer then
        debounce_timer:set_enabled(false)
    end
    debounce_timer = hl.timer(function()
        debounce_timer = nil
        evaluate(false)
    end, { timeout = DEBOUNCE_MS, type = "oneshot" })
end

local function sync_status()
    hl.exec_cmd((os.getenv("HOME") or "") .. "/.config/noctalia/hooks/sync-status.sh")
end

local function is_ws_visible(ws_id)
    for _, m in ipairs(hl.get_monitors() or {}) do
        local active = m.active_workspace
        local special = m.active_special_workspace
        if (active and active.id == ws_id) or (special and special.id == ws_id) then
            return true
        end
    end
    return false
end

function M.sync_badges(force)
    local windows = hl.get_windows() or {}
    local scratch = 0
    for _, w in ipairs(windows) do
        local ws = w.workspace
        if w.mapped and ws and ((ws.id and ws.id < 0) or (type(ws.name) == "string" and ws.name:match("^special:"))) then
            scratch = scratch + 1
        end
    end
    local ok, ap = pcall(require, "config.autopip")
    local pip = (ok and ap.is_active and ap.is_active()) and 1 or 0
    local payload = "scratch=" .. tostring(scratch) .. ",pip=" .. tostring(pip)
    if force == true or payload ~= last_badge_payload then
        last_badge_payload = payload
        hl.exec_cmd("noctalia msg plugin andiakbar/deskclock:status all badges:" .. payload)
    end
end

function M.set_unread_keys(csv)
    unread_keys = {}
    for k in tostring(csv or ""):gmatch("[^,]+") do
        if k ~= "" then
            unread_keys[k] = true
        end
    end
end

function M.focus_app(key, name)
    local best = nil
    for _, w in ipairs(hl.get_windows() or {}) do
        if w.mapped and not w.hidden and matches_app(w, key, name) then
            if not best or (w.focus_history_id or 9999) < (best.focus_history_id or 9999) then
                best = w
            end
        end
    end
    if best then
        hl.dispatch(hl.dsp.focus({ window = best }))
    else
        hl.exec_cmd("noctalia msg panel-toggle control-center notifications")
    end
end

function M.sync(force)
    if force == true then
        load_rects()
    end
    evaluate(force == true)
end

load_rects()

local EVENTS = {
    "workspace.active",
    "workspace.special_active",
    "workspace.move_to_monitor",
    "window.active",
    "window.open",
    "window.close",
    "window.destroy",
    "window.move_to_workspace",
    "window.fullscreen",
    "window.pin",
    "window.minimize",
    "window.update_state",
    "window.update_rules",
    "monitor.added",
    "monitor.removed",
    "monitor.layout_changed",
}

for _, ev in ipairs(EVENTS) do
    hl.on(ev, schedule_eval)
end

for _, ev in ipairs({ "monitor.added", "monitor.removed", "monitor.layout_changed" }) do
    hl.on(ev, sync_status)
end

hl.on("window.urgent", function(win)
    if type(win) ~= "table" then return end
    local ws = win.workspace
    local id = ws and ws.id
    if id ~= nil and not is_ws_visible(id) and not alerted_ws[id] then
        alerted_ws[id] = true
        hl.exec_cmd("noctalia msg workspace-alert-add " .. tostring(id))
    end
end)

hl.on("workspace.active", function(ws)
    if type(ws) == "table" and ws.id ~= nil and alerted_ws[ws.id] then
        alerted_ws[ws.id] = nil
        hl.exec_cmd("noctalia msg workspace-alert-clear " .. tostring(ws.id))
    end
end)

hl.on("window.active", function(win)
    if next(unread_keys) == nil or type(win) ~= "table" then return end
    local cleared = {}
    for key, _ in pairs(unread_keys) do
        if matches_app(win, key, nil) then
            table.insert(cleared, key)
        end
    end
    for _, key in ipairs(cleared) do
        unread_keys[key] = nil
        hl.exec_cmd("noctalia msg plugin andiakbar/deskclock:notifs all " .. sh_quote("clear-app:" .. key))
    end
end)

-- Sync once shortly after load/reload so Noctalia receives current state
M.init_timer = hl.timer(function()
    M.init_timer = nil
    M.sync(true)
    sync_status()
end, { timeout = 500, type = "oneshot" })

return M
