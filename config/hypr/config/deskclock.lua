-- Native Hyprland Lua Desk Clock overlap detector.
-- Replaces socat + periodic hyprctl polling in Noctalia's deskclock:barswap service.
-- Evaluates window overlap in-process and only invokes Noctalia IPC when covered state changes.

local DEBOUNCE_MS = 60
local FLOAT_FAST_MS = 1500
local FLOAT_MED_MS = 4000
local FLOAT_SLOW_MS = 10000
local RUNTIME_DIR     = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
local GAMEMODE_FILE   = RUNTIME_DIR .. "/tonal-gamemode-active"
local ECO_FILE        = RUNTIME_DIR .. "/tonal-eco-active"
local SYNC_STATUS_CMD = (os.getenv("HOME") or "") .. "/.config/noctalia/hooks/sync-status.sh"

local GLASS_EXACT = {
    ["kitty"]                         = true,
    ["foot"]                          = true,
    ["ghostty"]                       = true,
    ["konsole"]                       = true,
    ["Konsole"]                       = true,
    ["alacritty"]                     = true,
    ["Alacritty"]                     = true,
    ["gnome-terminal"]                = true,
    ["org.kde.dolphin"]               = true,
    ["org.kde.ark"]                   = true,
    ["kvantummanager"]                = true,
    ["qt5ct"]                         = true,
    ["qt6ct"]                         = true,
    ["org.gnome.TextEditor"]          = true,
    ["org.gnome.Calculator"]          = true,
    ["org.gnome.Nautilus"]            = true,
    ["nwg-look"]                      = true,
    ["org.pulseaudio.pavucontrol"]    = true,
    ["blueman-manager"]               = true,
    ["nm-connection-editor"]          = true,
    ["xdg-desktop-portal-gtk"]        = true,
    ["Xdg-desktop-portal-gtk"]        = true,
    ["noctalia.Noctalia"]             = true,
    ["dev.noctalia.Noctalia"]         = true,
    ["noctalia.Noctalia.Settings"]    = true,
    ["dev.noctalia.Noctalia.Settings"] = true,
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
local last_badge_scratch = nil
local last_badge_pip = nil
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

local function norm_match(nf, nt)
    if nf == "" or nt == "" then return false end
    if nf == nt then return true end
    if #nt >= 3 and nf:find(nt, 1, true) then return true end
    if #nf >= 3 and nt:find(nf, 1, true) then return true end
    return false
end

local function win_matches_norm(nc, ni, nt)
    if nt == "" then return false end
    return norm_match(nc, nt) or norm_match(ni, nt)
end

local function is_glass_class(cls)
    if type(cls) ~= "string" or cls == "" then return false end
    if GLASS_EXACT[cls] then return true end
    if cls:sub(1, 4) == "xfce" and cls:match("^xfce[0-9]?%-terminal$") then
        return true
    end
    return false
end

local function overlaps_rect(w, rx, ry, rw, rh)
    local at, sz = w.at, w.size
    if type(at) ~= "table" or type(sz) ~= "table" then return false end
    local x, y = at.x, at.y
    local ww, wh = sz.x, sz.y
    if not x or not y or not ww or not wh then return false end
    return x < rx + rw and x + ww > rx and y < ry + rh and y + wh > ry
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

local sync_badges_with_windows
local eval_mon_states = {}
local eval_ws_to_mons = {}
local eval_ws_lists = {}
local eval_entries = {}
local eval_float_entries = {}

evaluate = function(force, from_timer)
    local monitors = hl.get_monitors() or {}
    local windows = hl.get_windows() or {}
    local mon_states = eval_mon_states
    local ws_to_mons = eval_ws_to_mons
    local ws_lists = eval_ws_lists
    local active_monitors = 0
    local ws_list_count = 0

    for k in pairs(ws_to_mons) do
        ws_to_mons[k] = nil
    end

    for _, m in ipairs(monitors) do
        local name = m.name
        if name and name ~= "" then
            active_monitors = active_monitors + 1
            local rect = rects[name]
            local st = mon_states[active_monitors]
            if st then
                st.name = name
                st.hit = (rect == nil)
                st.has_rect = (rect ~= nil)
                st.rx, st.ry, st.rw, st.rh = 0, 0, 0, 0
                st.has_fullscreen_opaque = false
                st.tiled_opaque = 0
                st.tiled_glass = 0
            else
                st = {
                    name = name,
                    hit = (rect == nil),
                    has_rect = (rect ~= nil),
                    rx = 0, ry = 0, rw = 0, rh = 0,
                    has_fullscreen_opaque = false,
                    tiled_opaque = 0,
                    tiled_glass = 0,
                }
                mon_states[active_monitors] = st
            end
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
                st.rx = rect.x * sx + (m.x or 0)
                st.ry = rect.y * sy + (m.y or 0)
                st.rw = rect.w * sx
                st.rh = rect.h * sy
            end

            local active_ws = m.active_workspace
            local active_id = active_ws and active_ws.id
            if active_id ~= nil then
                local list = ws_to_mons[active_id]
                if list then
                    list[#list + 1] = st
                else
                    ws_list_count = ws_list_count + 1
                    list = ws_lists[ws_list_count]
                    if list then
                        list[1] = st
                        for i = 2, #list do list[i] = nil end
                    else
                        list = { st }
                        ws_lists[ws_list_count] = list
                    end
                    ws_to_mons[active_id] = list
                end
            end
            local special_ws = m.active_special_workspace
            local special_id = special_ws and special_ws.id
            if special_id ~= nil and special_id ~= active_id then
                local list = ws_to_mons[special_id]
                if list then
                    list[#list + 1] = st
                else
                    ws_list_count = ws_list_count + 1
                    list = ws_lists[ws_list_count]
                    if list then
                        list[1] = st
                        for i = 2, #list do list[i] = nil end
                    else
                        list = { st }
                        ws_lists[ws_list_count] = list
                    end
                    ws_to_mons[special_id] = list
                end
            end
        end
    end

    local float_entries = eval_float_entries
    local float_count = 0
    local has_floating = false
    local scratch = 0

    for _, w in ipairs(windows) do
        if w.mapped then
            local ws = w.workspace
            if ws then
                local ws_id = ws.id
                if (ws_id and ws_id < 0) or (type(ws.name) == "string" and ws.name:sub(1, 8) == "special:") then
                    scratch = scratch + 1
                end
                if not w.hidden and ws_id ~= nil then
                    local targets = ws_to_mons[ws_id]
                    if targets then
                        local is_float = w.floating and not w.pinned
                        local glass_checked = false
                        local is_glass = false
                        if is_float then
                            has_floating = true
                            local at, sz = w.at, w.size
                            local ax = type(at) == "table" and at.x or 0
                            local ay = type(at) == "table" and at.y or 0
                            local sx = type(sz) == "table" and sz.x or 0
                            local sy = type(sz) == "table" and sz.y or 0
                            float_count = float_count + 1
                            float_entries[float_count] = string.format("%s:%d,%d,%d,%d", tostring(w.address), ax, ay, sx, sy)
                        end
                        for i = 1, #targets do
                            local st = targets[i]
                            if st.has_rect and not st.hit and overlaps_rect(w, st.rx, st.ry, st.rw, st.rh) then
                                st.hit = true
                            end
                            if w.fullscreen == 2 then
                                if not glass_checked then
                                    is_glass = is_glass_class(w.class)
                                    glass_checked = true
                                end
                                if not is_glass then
                                    st.has_fullscreen_opaque = true
                                end
                            elseif not w.floating and not w.pinned then
                                if not glass_checked then
                                    is_glass = is_glass_class(w.class)
                                    glass_checked = true
                                end
                                if is_glass then
                                    st.tiled_glass = st.tiled_glass + 1
                                else
                                    st.tiled_opaque = st.tiled_opaque + 1
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local all_opaque_occluded = active_monitors > 0
    local entries = eval_entries
    for i = 1, active_monitors do
        local st = mon_states[i]
        if not (st.has_fullscreen_opaque or (st.tiled_opaque > 0 and st.tiled_glass == 0)) then
            all_opaque_occluded = false
        end
        entries[i] = st.name .. (st.hit and "=1" or "=0")
    end
    for i = active_monitors + 1, #entries do
        entries[i] = nil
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

    if active_monitors > 1 then
        table.sort(entries)
    end
    local payload = (active_monitors == 0) and "" or ((active_monitors == 1) and entries[1] or table.concat(entries, ","))
    local float_sig = ""
    if float_count > 0 then
        for i = float_count + 1, #float_entries do
            float_entries[i] = nil
        end
        if float_count > 1 then
            table.sort(float_entries)
        end
        float_sig = (float_count == 1) and float_entries[1] or table.concat(float_entries, ";")
    end
    update_float_watcher(has_floating, float_sig, from_timer == true)

    if payload ~= "" and (force == true or payload ~= last_payload) then
        last_payload = payload
        hl.exec_cmd("noctalia msg plugin andiakbar/deskclock:barswap all set:" .. payload)
    end
    sync_badges_with_windows(scratch, force)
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
    hl.exec_cmd(SYNC_STATUS_CMD)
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

sync_badges_with_windows = function(scratch, force)
    local ap = package.loaded["config.autopip"]
    if not ap then
        local ok, loaded = pcall(require, "config.autopip")
        if ok then ap = loaded end
    end
    local pip = (ap and ap.is_active and ap.is_active()) and 1 or 0
    if force == true or scratch ~= last_badge_scratch or pip ~= last_badge_pip then
        last_badge_scratch = scratch
        last_badge_pip = pip
        hl.exec_cmd("noctalia msg plugin andiakbar/deskclock:status all badges:scratch=" .. scratch .. ",pip=" .. pip)
    end
end

function M.sync_badges(force)
    local windows = hl.get_windows() or {}
    local scratch = 0
    for _, w in ipairs(windows) do
        if w.mapped then
            local ws = w.workspace
            if ws and ((ws.id and ws.id < 0) or (type(ws.name) == "string" and ws.name:sub(1, 8) == "special:")) then
                scratch = scratch + 1
            end
        end
    end
    sync_badges_with_windows(scratch, force)
end

function M.set_unread_keys(csv)
    local s = tostring(csv or "")
    if s == "" then
        if next(unread_keys) ~= nil then
            unread_keys = {}
        end
        return
    end
    unread_keys = {}
    for k in s:gmatch("[^,]+") do
        if k ~= "" then
            unread_keys[k] = norm_app(k)
        end
    end
end

function M.focus_app(key, name)
    local nk = (key and key ~= "") and norm_app(key) or ""
    local nn = (name and name ~= "") and norm_app(name) or ""
    local best = nil
    for _, w in ipairs(hl.get_windows() or {}) do
        if w.mapped and not w.hidden then
            local nc = norm_app(w.class)
            local ni = norm_app(w.initial_class)
            if (nk ~= "" and win_matches_norm(nc, ni, nk)) or (nn ~= "" and win_matches_norm(nc, ni, nn)) then
                if not best or (w.focus_history_id or 9999) < (best.focus_history_id or 9999) then
                    best = w
                end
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
    local nc = norm_app(win.class)
    local ni = norm_app(win.initial_class)
    if nc == "" and ni == "" then return end
    local cleared = nil
    for key, nkey in pairs(unread_keys) do
        if win_matches_norm(nc, ni, nkey) then
            cleared = cleared or {}
            cleared[#cleared + 1] = key
        end
    end
    if cleared then
        for i = 1, #cleared do
            local key = cleared[i]
            unread_keys[key] = nil
            hl.exec_cmd("noctalia msg plugin andiakbar/deskclock:notifs all " .. sh_quote("clear-app:" .. key))
        end
    end
end)

-- Sync once shortly after load/reload so Noctalia receives current state
M.init_timer = hl.timer(function()
    M.init_timer = nil
    M.sync(true)
    sync_status()
end, { timeout = 500, type = "oneshot" })

return M
