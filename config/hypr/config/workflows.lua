-- Hyprland 0.57 Lua workflow orchestration:
-- - Lazy-spawned drop-down Quake terminal (special:term) & Quick Notes scratchpad (special:notes)
-- - Manual always-on-top pinning (cooperating with config.autopip & deskclock badges)
-- - Centered Smart-Float size cycling (Compact / Medium / Theater) with top-bar clearance
-- - Top-bar-integrated submaps (Resize, Window Marks & Run-or-Raise)
-- Zero idle daemons and zero idle timers (<1.2 GiB RAM budget).

local HOME = os.getenv("HOME") or ""

local DROPTERM_CLASS = "tonal-dropterm"
local DROPTERM_WS    = "term"
local DROPTERM_CMD   = 'uwsm app -- kitty --class tonal-dropterm --title "Tonal Dropterm"'

local NOTES_CLASS    = "tonal-notes"
local NOTES_WS       = "notes"

local REVEAL_DELAY_MS  = 80
local REVEAL_EXPIRY_MS = 3000

local TOP_BAR_CLEARANCE = 52

local SMART_FLOAT_PRESETS = {
    { label = "Compact", w = 0.44, h = 0.50 },
    { label = "Medium",  w = 0.64, h = 0.70 },
    { label = "Theater", w = 0.82, h = 0.84 },
}

local PIN_DEFAULT_W = 0.64
local PIN_DEFAULT_H = 0.70

local EXCLUDED_TERM_CLASSES = {
    ["tonal-dropterm"]      = true,
    ["tonal-notes"]         = true,
    ["tonal-preset-prompt"] = true,
    ["tonal-btop-float"]    = true,
}

local BROWSER_CLASSES = {
    ["firefox"]       = true,
    ["zen"]           = true,
    ["google-chrome"] = true,
    ["chromium"]      = true,
}

local SUBMAP_ICONS = {
    resize = "arrows-move",
    marks  = "bookmarks",
}

local M = {}

local marks = {}                -- slot (1..9) -> window address
local float_tier = {}           -- window address -> SMART_FLOAT_PRESETS index
local pending_reveals = {}      -- ws_name -> { timer, hook, expiry }
local current_submap_name = nil
local current_submap_label = nil

-- ============================================================================
-- Helpers
-- ============================================================================

local function sh_quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function is_hl_obj(v)
    local t = type(v)
    return t == "userdata" or t == "table"
end

local function path_exists(path)
    if type(path) ~= "string" or path == "" then return false end
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

local function osd(icon, text)
    hl.exec_cmd("noctalia msg osd-show " .. sh_quote(icon) .. " " .. sh_quote(text) .. " >/dev/null 2>&1")
end

local function push_submap(label)
    hl.exec_cmd("noctalia msg plugin andiakbar/deskclock:status all " .. sh_quote("submap:" .. (label or "")) .. " >/dev/null 2>&1")
end

local function sync_deskclock_badges(force)
    local dc = package.loaded["config.deskclock"]
    if not dc then
        local ok, loaded = pcall(require, "config.deskclock")
        if ok then dc = loaded end
    end
    if dc and type(dc.sync_badges) == "function" then
        dc.sync_badges(force == true)
    end
end

local function has_tag(w, tag_name)
    if not is_hl_obj(w) then return false end
    local tags = w.tags
    if type(tags) ~= "table" then return false end
    if tags[tag_name] == true then return true end
    local dyn = tag_name .. "*"
    for k, v in pairs(tags) do
        if (k == tag_name or k == dyn) and v then return true end
        if v == tag_name or v == dyn then return true end
    end
    return false
end

local function is_pip_title(title)
    if type(title) ~= "string" or title == "" then return false end
    local b = title:byte(1)
    if b ~= 80 and b ~= 112 then return false end
    return title:match("^[Pp]icture[-%s]?[Ii]n[-%s]?[Pp]icture") ~= nil
end

local function is_pip_window(w)
    return has_tag(w, "autopip") or is_pip_title(w.title)
end

local function monitor_logical_bounds(mon)
    local scale = (mon and mon.scale and mon.scale > 0) and mon.scale or 1
    local raw_w = (mon and mon.width) or 1920
    local raw_h = (mon and mon.height) or 1080
    local tr = (mon and mon.transform) or 0
    if tr == 1 or tr == 3 or tr == 5 or tr == 7 then
        raw_w, raw_h = raw_h, raw_w
    end
    return (mon and mon.x) or 0, (mon and mon.y) or 0, raw_w / scale, raw_h / scale
end

local function place_centered_fraction(w, mon, frac_w, frac_h)
    local mx, my, mw, mh = monitor_logical_bounds(mon)
    local tw = math.max(160, math.floor(mw * frac_w + 0.5))
    local th = math.max(120, math.floor(mh * frac_h + 0.5))
    local min_y = my + TOP_BAR_CLEARANCE
    local max_h = math.max(120, math.floor((my + mh - 8) - min_y))
    if th > max_h then
        th = max_h
    end
    local tx = math.floor(mx + (mw - tw) / 2 + 0.5)
    local ty = math.floor(my + (mh - th) / 2 + 0.5)
    if ty < min_y then
        ty = min_y
    end
    local max_y = my + mh - th - 8
    if max_y >= min_y and ty > max_y then
        ty = math.floor(max_y + 0.5)
    end
    hl.dispatch(hl.dsp.window.resize({ x = tw, y = th, window = w }))
    hl.dispatch(hl.dsp.window.move({ x = tx, y = ty, relative = false, window = w }))
end

-- ============================================================================
-- XDG Documents & Quick Notes file resolution (pure Lua)
-- ============================================================================

local function resolve_documents_dir()
    local cfg_home = os.getenv("XDG_CONFIG_HOME")
    local candidates = {}
    if cfg_home and cfg_home ~= "" then
        candidates[#candidates + 1] = cfg_home .. "/user-dirs.dirs"
    end
    local default_ud = HOME .. "/.config/user-dirs.dirs"
    if candidates[1] ~= default_ud then
        candidates[#candidates + 1] = default_ud
    end

    for i = 1, #candidates do
        local f = io.open(candidates[i], "r")
        if f then
            for raw in f:lines() do
                local line = raw:match("^%s*(.-)%s*$")
                if line ~= "" and line:sub(1, 1) ~= "#" then
                    local val = line:match('^XDG_DOCUMENTS_DIR%s*=%s*"(.-)"%s*$')
                        or line:match("^XDG_DOCUMENTS_DIR%s*=%s*'([^']*)'%s*$")
                        or line:match("^XDG_DOCUMENTS_DIR%s*=%s*(%S+)%s*$")
                    if val and val ~= "" then
                        val = val:gsub("\\(.)", "%1")
                        val = val:gsub("%${HOME}", function() return HOME end)
                        val = val:gsub("%$HOME", function() return HOME end)
                        val = val:gsub("/+$", "")
                        if val ~= "" then
                            f:close()
                            return val
                        end
                    end
                end
            end
            f:close()
        end
    end

    local dokumen = HOME .. "/Dokumen"
    if path_exists(dokumen) then
        return dokumen
    end
    return HOME .. "/Documents"
end

local function ensure_notes_file()
    local docs = resolve_documents_dir()
    local dir = docs .. "/Notes"
    local path = dir .. "/scratch.md"
    if path_exists(path) then
        return path
    end
    local wf = io.open(path, "w")
    if not wf then
        os.execute("mkdir -p " .. sh_quote(dir))
        wf = io.open(path, "w")
    end
    if wf then
        wf:write("# Scratch Notes\n\n")
        wf:close()
    end
    return path
end

function M.notes_path()
    return resolve_documents_dir() .. "/Notes/scratch.md"
end

-- ============================================================================
-- Lazy-spawn special workspace overlays (Dropterm & Quick Notes)
-- ============================================================================

local function is_special_active_on_focused(full_ws_name)
    local mon = hl.get_active_monitor()
    local sw = mon and mon.active_special_workspace
    return sw ~= nil and sw.name == full_ws_name
end

local function find_mapped_by_class(class_name)
    for _, w in ipairs(hl.get_windows() or {}) do
        if w.mapped and (w.class == class_name or w.initial_class == class_name) then
            return w
        end
    end
    return nil
end

local function clear_pending_reveal(ws_name)
    local p = pending_reveals[ws_name]
    if not p then return end
    pending_reveals[ws_name] = nil
    if p.timer then
        pcall(function() p.timer:set_enabled(false) end)
    end
    if p.expiry then
        pcall(function() p.expiry:set_enabled(false) end)
    end
    if p.hook then
        pcall(function() p.hook:remove() end)
    end
end

local function toggle_special_app(class_name, ws_name, build_cmd)
    local full_ws = "special:" .. ws_name
    local existing = find_mapped_by_class(class_name)
    if existing then
        clear_pending_reveal(ws_name)
        hl.dispatch(hl.dsp.workspace.toggle_special(ws_name))
        return
    end

    -- Avoid spawning a duplicate while the initial instance is still launching
    if pending_reveals[ws_name] then
        if not is_special_active_on_focused(full_ws) then
            hl.dispatch(hl.dsp.workspace.toggle_special(ws_name))
        end
        return
    end

    local cmd = build_cmd()
    local state = {}
    pending_reveals[ws_name] = state

    state.hook = hl.on("window.open", function(w)
        if pending_reveals[ws_name] ~= state or not is_hl_obj(w) then return end
        if w.class ~= class_name and w.initial_class ~= class_name then return end
        clear_pending_reveal(ws_name)
        if not is_special_active_on_focused(full_ws) then
            hl.dispatch(hl.dsp.workspace.toggle_special(ws_name))
        end
        hl.dispatch(hl.dsp.focus({ window = w }))
    end)

    state.timer = hl.timer(function()
        if pending_reveals[ws_name] ~= state then return end
        state.timer = nil
        if not is_special_active_on_focused(full_ws) then
            hl.dispatch(hl.dsp.workspace.toggle_special(ws_name))
        end
    end, { timeout = REVEAL_DELAY_MS, type = "oneshot" })

    state.expiry = hl.timer(function()
        if pending_reveals[ws_name] == state then
            clear_pending_reveal(ws_name)
        end
    end, { timeout = REVEAL_EXPIRY_MS, type = "oneshot" })

    hl.exec_cmd(cmd)
end

function M.toggle_dropterm()
    toggle_special_app(DROPTERM_CLASS, DROPTERM_WS, function()
        return DROPTERM_CMD
    end)
end

function M.toggle_notes()
    toggle_special_app(NOTES_CLASS, NOTES_WS, function()
        local path = ensure_notes_file()
        return 'uwsm app -- kitty --class tonal-notes --title "Scratch Notes" -e nvim ' .. sh_quote(path)
    end)
end

-- ============================================================================
-- Pinning (Always on Top) & Smart-Float presets
-- ============================================================================

function M.toggle_pin()
    local w = hl.get_active_window()
    if not is_hl_obj(w) then return end

    if has_tag(w, "autopip") then
        local ap = package.loaded["config.autopip"]
        if not ap then
            local ok, loaded = pcall(require, "config.autopip")
            if ok then ap = loaded end
        end
        if ap and type(ap.restore) == "function" then
            ap.restore()
            osd("pin", "PiP: Restored")
        elseif ap and type(ap.close_active) == "function" then
            ap.close_active()
        end
        sync_deskclock_badges(true)
        return
    end

    local was_pinned = (w.pinned == true)
    local addr = w.address

    if not was_pinned and not w.floating then
        if (w.fullscreen or 0) ~= 0 then
            hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = w }))
        end
        hl.dispatch(hl.dsp.window.float({ action = "on", window = w }))
        local mon = w.monitor or hl.get_active_monitor()
        if mon then
            place_centered_fraction(w, mon, PIN_DEFAULT_W, PIN_DEFAULT_H)
            if addr then float_tier[addr] = 2 end
        else
            hl.dispatch(hl.dsp.window.center())
        end
    end

    hl.dispatch(hl.dsp.window.pin())

    local cur = addr and hl.get_window("address:" .. addr)
    local now_pinned = (cur and cur.pinned == true) or (cur == nil and not was_pinned)
    if now_pinned then
        osd("pin", "Pin: On (Always on Top)")
    else
        osd("pin", "Pin: Off")
    end
    sync_deskclock_badges(true)
end

function M.focus_or_unpin_pinned()
    local best = nil
    for _, w in ipairs(hl.get_windows() or {}) do
        if w.mapped and not w.hidden and w.pinned == true and not is_pip_window(w) then
            if not best or (w.focus_history_id or 999999) < (best.focus_history_id or 999999) then
                best = w
            end
        end
    end
    if not best then return end

    local active = hl.get_active_window()
    if is_hl_obj(active) and active.address == best.address then
        hl.dispatch(hl.dsp.window.pin({ action = "off", window = best }))
        osd("pin", "Pin: Off")
        sync_deskclock_badges(true)
        return
    end

    hl.dispatch(hl.dsp.focus({ window = best }))
end

function M.cycle_smart_float()
    local w = hl.get_active_window()
    if not is_hl_obj(w) then return end
    local mon = w.monitor or hl.get_active_monitor()
    if not mon then return end

    local addr = w.address
    local next_idx = 1

    if not w.floating then
        if (w.fullscreen or 0) ~= 0 then
            hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = w }))
        end
        hl.dispatch(hl.dsp.window.float({ action = "on", window = w }))
        next_idx = 1
    elseif addr and float_tier[addr] then
        next_idx = (float_tier[addr] % #SMART_FLOAT_PRESETS) + 1
    else
        local _, _, mw, mh = monitor_logical_bounds(mon)
        local sz = w.size
        if type(sz) == "table" and mw > 0 and mh > 0 then
            local rw = (sz.x or 0) / mw
            local rh = (sz.y or 0) / mh
            for i = 1, #SMART_FLOAT_PRESETS do
                local p = SMART_FLOAT_PRESETS[i]
                if math.abs(rw - p.w) < 0.06 and math.abs(rh - p.h) < 0.06 then
                    next_idx = (i % #SMART_FLOAT_PRESETS) + 1
                    break
                end
            end
        end
    end

    local preset = SMART_FLOAT_PRESETS[next_idx]
    place_centered_fraction(w, mon, preset.w, preset.h)
    if addr then
        float_tier[addr] = next_idx
    end
    osd("aspect-ratio", "Float: " .. preset.label)
end

-- ============================================================================
-- Submaps & Top-bar Pill Integration
-- ============================================================================

function M.enter_submap(name, label, opts)
    if type(name) ~= "string" or name == "" then return end
    local lbl = (type(label) == "string" and label ~= "") and label or name
    current_submap_name = name
    current_submap_label = lbl
    hl.dispatch(hl.dsp.submap(name))
    push_submap(lbl)
    if not (opts and opts.silent == true) then
        local icon = (opts and opts.icon) or SUBMAP_ICONS[name] or "keyboard"
        local text = (opts and opts.osd) or (lbl .. " Mode (Esc/Enter)")
        osd(icon, text)
    end
end

function M.exit_submap(opts)
    local prev_name = current_submap_name
    local prev_label = current_submap_label
    current_submap_name = nil
    current_submap_label = nil
    hl.dispatch(hl.dsp.submap("reset"))
    push_submap("")
    if not (opts and opts.silent == true) then
        local icon = (opts and opts.icon) or (prev_name and SUBMAP_ICONS[prev_name]) or "keyboard"
        local text = (opts and opts.osd) or ((prev_label or "Submap") .. " Mode: Off")
        osd(icon, text)
    end
end

-- ============================================================================
-- Window Marks & Run-or-Raise Submap ("marks")
-- ============================================================================

local function focus_window_safe(win)
    local ws = win.workspace
    if ws and ws.special and type(ws.name) == "string" then
        local sp_name = ws.name:gsub("^special:", "")
        if sp_name ~= "" and not is_special_active_on_focused(ws.name) then
            hl.dispatch(hl.dsp.workspace.toggle_special(sp_name))
        end
    end
    hl.dispatch(hl.dsp.focus({ window = win }))
end

local function window_label(w)
    if type(w.class) == "string" and w.class ~= "" then
        return w.class
    end
    if type(w.initial_class) == "string" and w.initial_class ~= "" then
        return w.initial_class
    end
    if type(w.title) == "string" and w.title ~= "" then
        return w.title:sub(1, 32)
    end
    return "Window"
end

local function mark_or_focus(slot)
    local addr = marks[slot]
    if addr then
        local target = hl.get_window("address:" .. addr)
        if is_hl_obj(target) and target.mapped then
            M.exit_submap({ silent = true })
            focus_window_safe(target)
            return
        end
        marks[slot] = nil
    end

    local active = hl.get_active_window()
    M.exit_submap({ silent = true })
    if is_hl_obj(active) and active.mapped and active.address then
        marks[slot] = active.address
        osd("bookmark", string.format("Marked [%d]: %s", slot, window_label(active)))
    else
        osd("alert-triangle", "Mark: No active window")
    end
end

local function set_or_clear_mark(slot)
    local active = hl.get_active_window()
    M.exit_submap({ silent = true })
    if not (is_hl_obj(active) and active.mapped and active.address) then
        osd("alert-triangle", "Mark: No active window")
        return
    end
    if marks[slot] == active.address then
        marks[slot] = nil
        osd("bookmark", string.format("Unmarked [%d]", slot))
    else
        marks[slot] = active.address
        osd("bookmark", string.format("Marked [%d]: %s", slot, window_label(active)))
    end
end

local function clear_all_marks()
    marks = {}
    M.exit_submap({ silent = true })
    osd("bookmarks", "Marks Cleared")
end

local function run_or_raise(matcher, launch_cmd)
    local best_visible = nil
    local best_any = nil
    for _, w in ipairs(hl.get_windows() or {}) do
        if w.mapped and matcher(w) then
            local fid = w.focus_history_id or 999999
            if not w.hidden then
                if not best_visible or fid < (best_visible.focus_history_id or 999999) then
                    best_visible = w
                end
            end
            if not best_any or fid < (best_any.focus_history_id or 999999) then
                best_any = w
            end
        end
    end

    local target = best_visible or best_any
    M.exit_submap({ silent = true })
    if target then
        focus_window_safe(target)
    elseif type(launch_cmd) == "string" and launch_cmd ~= "" then
        hl.exec_cmd("uwsm app -- " .. launch_cmd)
    end
end

local function is_browser_window(w)
    local cls = (w.class or ""):lower()
    local icls = (w.initial_class or ""):lower()
    return BROWSER_CLASSES[cls] == true or BROWSER_CLASSES[icls] == true
end

local function is_file_manager_window(w)
    return w.class == "org.kde.dolphin" or w.initial_class == "org.kde.dolphin"
end

local function is_terminal_window(w)
    local cls = w.class or ""
    local icls = w.initial_class or ""
    if EXCLUDED_TERM_CLASSES[cls] or EXCLUDED_TERM_CLASSES[icls] then
        return false
    end
    return cls == "kitty" or icls == "kitty"
end

local function is_calculator_window(w)
    local cls = w.class or ""
    local icls = w.initial_class or ""
    return cls == "org.gnome.Calculator"
        or icls == "org.gnome.Calculator"
        or cls:match("[Cc]alc") ~= nil
        or icls:match("[Cc]alc") ~= nil
end

function M.enter_marks_submap()
    M.enter_submap("marks", "Marks", {
        icon = "bookmarks",
        osd  = "Marks & Apps (1-9, w/e/t/c/n, Esc)",
    })
end

hl.define_submap("marks", function()
    for i = 1, 9 do
        local slot = i
        local key = tostring(slot)
        hl.bind(key, function() mark_or_focus(slot) end, { desc = "[Marks] Focus or set mark " .. key })
        hl.bind("SHIFT + " .. key, function() set_or_clear_mark(slot) end, { desc = "[Marks] Overwrite or clear mark " .. key })
    end

    hl.bind("0", clear_all_marks, { desc = "[Marks] Clear all window marks" })
    hl.bind("BackSpace", clear_all_marks, { desc = "[Marks] Clear all window marks" })

    hl.bind("w", function() run_or_raise(is_browser_window, BROWSER or "firefox") end, { desc = "[Marks] Focus or launch browser" })
    hl.bind("b", function() run_or_raise(is_browser_window, BROWSER or "firefox") end, { desc = "[Marks] Focus or launch browser" })
    hl.bind("e", function() run_or_raise(is_file_manager_window, FILE_MANAGER or "dolphin") end, { desc = "[Marks] Focus or launch file manager" })
    hl.bind("t", function() run_or_raise(is_terminal_window, TERMINAL or "kitty") end, { desc = "[Marks] Focus or launch terminal" })
    hl.bind("c", function() run_or_raise(is_calculator_window, CALCULATOR or "gnome-calculator") end, { desc = "[Marks] Focus or launch calculator" })
    hl.bind("n", function()
        M.exit_submap({ silent = true })
        M.toggle_notes()
    end, { desc = "[Marks] Toggle Quick Notes scratchpad" })

    hl.bind("Escape", function() M.exit_submap() end, { desc = "[Marks] Exit marks mode" })
    hl.bind("Return", function() M.exit_submap() end, { desc = "[Marks] Exit marks mode" })
    hl.bind("SUPER + M", function() M.exit_submap() end, { desc = "[Marks] Exit marks mode" })
end)

-- ============================================================================
-- Lifecycle Hooks (zero idle timers)
-- ============================================================================

local function cleanup_window(win)
    if not is_hl_obj(win) then return end
    local addr = win.address
    if not addr then return end
    float_tier[addr] = nil
    for slot, marked_addr in pairs(marks) do
        if marked_addr == addr then
            marks[slot] = nil
        end
    end
end

hl.on("window.close", cleanup_window)
hl.on("window.destroy", cleanup_window)

hl.on("config.reloaded", function()
    current_submap_name = nil
    current_submap_label = nil
    push_submap("")
end)

hl.on("config.unload", function()
    clear_pending_reveal(DROPTERM_WS)
    clear_pending_reveal(NOTES_WS)
end)

return M
