local mainMod = "SUPER"
local noctCall = "noctalia msg "
local launchPrefix = "uwsm app -- " -- if you are not using UWSM, make this empty (e.g. "")
local homeDir = os.getenv("HOME") or ""

local function app_name(cmd)
    return (cmd or ""):match("^%S+") or ""
end

local function workflows()
    return package.loaded["config.workflows"] or require("config.workflows")
end

---------------------------
---- WINDOW MANAGEMENT ----
---------------------------

-- Window manipulation
hl.bind(mainMod .. " + Escape",      hl.dsp.exec_cmd("hyprctl kill"), { desc = "[Window] Force-kill window (click to select)" })
hl.bind(mainMod .. " + Q",           function() (package.loaded["config.autopip"] or require("config.autopip")).close_active() end, { desc = "[Window] Close active window (or exit PiP)" })
hl.bind(mainMod .. " + ALT + Space",     hl.dsp.window.float({ action = "toggle" }), { desc = "[Window] Toggle floating" })
hl.bind(mainMod .. " + CONTROL + Space", function() workflows().cycle_smart_float() end, { desc = "[Window] Cycle smart-float size (compact / medium / theater)" })
hl.bind(mainMod .. " + Y",               function() workflows().toggle_pin() end, { desc = "[Window] Pin / unpin floating window (always on top)" })
hl.bind(mainMod .. " + M",               function() workflows().enter_marks_submap() end, { desc = "[Window] Window marks & run-or-raise (1-9, w/e/t/c/n)" })
hl.bind(mainMod .. " + D",               hl.dsp.window.fullscreen({ mode = 1 }), { desc = "[Window] Maximize window (keeps bar)" })
hl.bind(mainMod .. " + F",           hl.dsp.window.fullscreen(), { desc = "[Window] Toggle fullscreen" })
hl.bind(mainMod .. " + J",           hl.dsp.layout("togglesplit"), { desc = "[Window] Toggle split orientation" })

-- Window groups (tabbed windows)
hl.bind(mainMod .. " + G",           hl.dsp.group.toggle(), { desc = "[Window] Toggle window group" })
hl.bind(mainMod .. " + SHIFT + G",   hl.dsp.group.lock(), { desc = "[Window] Lock/unlock active group" })
hl.bind(mainMod .. " + ALT + Left",  hl.dsp.group.prev(), { desc = "[Window] Previous window in group" })
hl.bind(mainMod .. " + ALT + Right", hl.dsp.group.next(), { desc = "[Window] Next window in group" })

-- Keyboard resize submap
local function enter_resize_submap()
    workflows().enter_submap("resize", "Resize")
end

local function exit_resize_submap()
    workflows().exit_submap()
end

hl.bind(mainMod .. " + R", enter_resize_submap, { desc = "[Window] Enter keyboard resize mode" })

hl.define_submap("resize", function()
    hl.bind("Right", hl.dsp.window.resize({ x = 30,  y = 0,   relative = true }), { repeating = true, desc = "[Resize] Wider" })
    hl.bind("Left",  hl.dsp.window.resize({ x = -30, y = 0,   relative = true }), { repeating = true, desc = "[Resize] Narrower" })
    hl.bind("Up",    hl.dsp.window.resize({ x = 0,   y = -30, relative = true }), { repeating = true, desc = "[Resize] Shorter" })
    hl.bind("Down",  hl.dsp.window.resize({ x = 0,   y = 30,  relative = true }), { repeating = true, desc = "[Resize] Taller" })
    hl.bind("l",     hl.dsp.window.resize({ x = 30,  y = 0,   relative = true }), { repeating = true, desc = "[Resize] Wider" })
    hl.bind("h",     hl.dsp.window.resize({ x = -30, y = 0,   relative = true }), { repeating = true, desc = "[Resize] Narrower" })
    hl.bind("k",     hl.dsp.window.resize({ x = 0,   y = -30, relative = true }), { repeating = true, desc = "[Resize] Shorter" })
    hl.bind("j",     hl.dsp.window.resize({ x = 0,   y = 30,  relative = true }), { repeating = true, desc = "[Resize] Taller" })

    hl.bind("Escape",          exit_resize_submap, { desc = "[Resize] Exit resize mode" })
    hl.bind("Return",          exit_resize_submap, { desc = "[Resize] Exit resize mode" })
    hl.bind(mainMod .. " + R", exit_resize_submap, { desc = "[Resize] Exit resize mode" })
end)

-- Change focus
hl.bind(mainMod .. " + Left",  hl.dsp.focus({ direction = "left" }), { desc = "[Window] Focus window left" })
hl.bind(mainMod .. " + Right", hl.dsp.focus({ direction = "right" }), { desc = "[Window] Focus window right" })
hl.bind(mainMod .. " + Up",    hl.dsp.focus({ direction = "up" }), { desc = "[Window] Focus window up" })
hl.bind(mainMod .. " + Down",  hl.dsp.focus({ direction = "down" }), { desc = "[Window] Focus window down" })
hl.bind("ALT + Tab",           hl.dsp.window.cycle_next(), { desc = "[Window] Cycle to next window" })
hl.bind(mainMod .. " + Tab",   hl.dsp.exec_cmd(noctCall .. "window-switcher"), { desc = "[Window] Open window switcher" })

-- Move active window around workspaces & monitors
hl.bind(mainMod .. " + SHIFT + Up",                   hl.dsp.window.move({ direction = "u" }), { desc = "[Window] Move window up" })
hl.bind(mainMod .. " + SHIFT + Right",                hl.dsp.window.move({ direction = "r" }), { desc = "[Window] Move window right" })
hl.bind(mainMod .. " + SHIFT + Left",                 hl.dsp.window.move({ direction = "l" }), { desc = "[Window] Move window left" })
hl.bind(mainMod .. " + SHIFT + Down",                 hl.dsp.window.move({ direction = "d" }), { desc = "[Window] Move window down" })
for i = 1, NUM_WPM do
    hl.bind(mainMod .. " + SHIFT + " .. i % 10, hl.dsp.window.move({ workspace = i }), { desc = "[Window] Move window to workspace 1–" .. NUM_WPM })
end
hl.bind(mainMod .. " + SHIFT + mouse_up",             hl.dsp.window.move({ monitor   = "-1" }), { desc = "[Window] Move window to previous monitor" })
hl.bind(mainMod .. " + SHIFT + mouse_down",           hl.dsp.window.move({ monitor   = "+1" }), { desc = "[Window] Move window to next monitor" })
hl.bind(mainMod .. " + CONTROL + SHIFT + Right",      hl.dsp.window.move({ workspace = "m+1" }), { desc = "[Window] Move window to next workspace (current monitor)" })
hl.bind(mainMod .. " + CONTROL + SHIFT + Left",       hl.dsp.window.move({ workspace = "m-1" }), { desc = "[Window] Move window to previous workspace (current monitor)" })
hl.bind(mainMod .. " + CONTROL + SHIFT + mouse_up",   hl.dsp.window.move({ workspace = "m-1" }), { desc = "[Window] Move window to previous workspace (current monitor)" })
hl.bind(mainMod .. " + CONTROL + SHIFT + mouse_down", hl.dsp.window.move({ workspace = "m+1" }), { desc = "[Window] Move window to next workspace (current monitor)" })
for i = 1, NUM_WPM do
    local key = i % 10
    hl.bind(mainMod .. " + SHIFT + CONTROL + " .. key, hl.dsp.window.move({ workspace = "m~" .. i }), { desc = "[Window] Move window to workspace 1–" .. NUM_WPM .. " (current monitor)" })
end

-- Move & Resize with mouse
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { desc = "[Window] Move window (drag)" })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { desc = "[Window] Resize window (drag)" })

-- Zoom
local function zoomfunction(value)
    local zoomvalue = hl.get_config("cursor:zoom_factor")
    local next_val = math.max(1.0, math.min(3.0, zoomvalue + value))
    if next_val ~= zoomvalue then
        hl.config({ cursor = { zoom_factor = next_val } })
    end
end
hl.bind(mainMod .. " + Minus", function() zoomfunction(-0.3) end, { repeating = true, desc = "[Zoom] Zoom out screen" })
hl.bind(mainMod .. " + Plus", function() zoomfunction(0.3) end, { repeating = true, desc = "[Zoom] Zoom in screen" })

--# Zoom with keypad
hl.bind(mainMod .. " + code:82", function() zoomfunction(-0.3) end, { repeating = true, desc = "[Zoom] Zoom out screen (numpad)" })
hl.bind(mainMod .. " + code:86", function() zoomfunction(0.3) end, { repeating = true, desc = "[Zoom] Zoom in screen (numpad)" })


------------------
---- LAUNCHER ----
------------------

hl.bind(mainMod .. " + Return",     hl.dsp.exec_cmd(launchPrefix .. TERMINAL), { desc = "[Launch] Terminal (" .. app_name(TERMINAL) .. ")" })
hl.bind(mainMod .. " + E",          hl.dsp.exec_cmd(launchPrefix .. FILE_MANAGER), { desc = "[Launch] File manager (" .. app_name(FILE_MANAGER) .. ")" })
hl.bind(mainMod .. " + T",          hl.dsp.exec_cmd(launchPrefix .. EDITOR), { desc = "[Launch] Text editor (" .. app_name(EDITOR) .. ")" })
hl.bind(mainMod .. " + C",          hl.dsp.exec_cmd(launchPrefix .. CALCULATOR), { desc = "[Launch] Calculator (" .. app_name(CALCULATOR) .. ")" })
hl.bind("XF86Calculator",           hl.dsp.exec_cmd(launchPrefix .. CALCULATOR), { desc = "[Launch] Calculator (" .. app_name(CALCULATOR) .. ")" })
hl.bind(mainMod .. " + W",          hl.dsp.exec_cmd(launchPrefix .. BROWSER), { desc = "[Launch] Browser (" .. app_name(BROWSER) .. ")" })
hl.bind("CONTROL + SHIFT + Escape", hl.dsp.exec_cmd(launchPrefix .. TERMINAL .. " -e btop"), { desc = "[Launch] System monitor (btop)" })
hl.bind(mainMod .. " + Z",          hl.dsp.exec_cmd(noctCall .. "settings-toggle"), { desc = "[Shell] Toggle Noctalia settings" })
hl.bind(mainMod .. " + X",          hl.dsp.exec_cmd(noctCall .. "panel-toggle control-center"), { desc = "[Shell] Toggle control center" })
hl.bind(mainMod .. " + Space",      hl.dsp.exec_cmd(noctCall .. "panel-toggle launcher"), { desc = "[Launch] Toggle app launcher" })
hl.bind(mainMod .. " + period",     hl.dsp.exec_cmd(noctCall .. "panel-toggle launcher /emo"), { desc = "[Launch] Open emoji picker" })
hl.bind(mainMod .. " + L",          hl.dsp.exec_cmd(noctCall .. "session lock"), { desc = "[Session] Lock screen" })
hl.bind(mainMod .. " + ALT + C",    hl.dsp.exec_cmd(noctCall .. "panel-toggle session"), { desc = "[Session] Open power / session menu" })
hl.bind(mainMod .. " + O",          hl.dsp.exec_cmd(homeDir .. "/.config/hypr/scripts/quick-hub.sh"), { desc = "[Shell] Open Quick Hub (toggles, audio, cheatsheet)" })
hl.bind(mainMod .. " + slash",      hl.dsp.exec_cmd(homeDir .. "/.config/hypr/scripts/quick-hub.sh --keybinds"), { desc = "[Shell] Open keybind cheatsheet" })

---------------------------
---- HARDWARE CONTROLS ----
---------------------------

-- Audio
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(noctCall .. "volume-up"),   { locked = true, repeating = true, desc = "[Audio] Increase volume" })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(noctCall .. "volume-down"), { locked = true, repeating = true, desc = "[Audio] Decrease volume" })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd(noctCall .. "volume-mute"), { locked = true, desc = "[Audio] Mute / unmute speaker" })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd(noctCall .. "mic-mute"),    { locked = true, desc = "[Audio] Mute / unmute microphone" })

-- Media
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd(noctCall .. "media toggle"),   { locked = true, desc = "[Media] Play / pause media" })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd(noctCall .. "media toggle"),   { locked = true, desc = "[Media] Play / pause media" })
hl.bind("XF86AudioNext",  hl.dsp.exec_cmd(noctCall .. "media next"),     { locked = true, desc = "[Media] Next media track" })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd(noctCall .. "media previous"), { locked = true, desc = "[Media] Previous media track" })

-- Brightness
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd(noctCall .. "brightness-up"),   { locked = true, repeating = true, desc = "[Display] Increase screen brightness" })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(noctCall .. "brightness-down"), { locked = true, repeating = true, desc = "[Display] Decrease screen brightness" })

-------------------
---- UTILITIES ----
-------------------

-- Screen Capture
hl.bind(mainMod .. " + P",             hl.dsp.exec_cmd("hyprpicker -a -n"), { desc = "[Capture] Pick color from screen (copies hex)" })
hl.bind("Print",                       hl.dsp.exec_cmd(noctCall .. "screenshot-region"), { desc = "[Capture] Screenshot region (opens in Satty)" })
hl.bind(mainMod .. " + Print",         hl.dsp.exec_cmd(noctCall .. "screenshot-fullscreen"), { desc = "[Capture] Screenshot fullscreen (opens in Satty)" })
hl.bind(mainMod .. " + ALT + Print",   hl.dsp.exec_cmd(noctCall .. "screenshot-window"), { desc = "[Capture] Screenshot active window (opens in Satty)" })
hl.bind(mainMod .. " + SHIFT + Print", hl.dsp.exec_cmd(noctCall .. "annotate"), { desc = "[Capture] Annotate current screen" })
hl.bind(mainMod .. " + SHIFT + O",     hl.dsp.exec_cmd(homeDir .. "/.config/hypr/scripts/ocr-region.sh"), { desc = "[Capture] OCR region to clipboard" })
hl.bind(mainMod .. " + SHIFT + Q",     hl.dsp.exec_cmd(homeDir .. "/.config/hypr/scripts/qr-tool.sh"), { desc = "[Capture] QR code toolkit (scan / clipboard / Wi-Fi)" })
hl.bind(mainMod .. " + SHIFT + R",     hl.dsp.exec_cmd(homeDir .. "/.config/hypr/scripts/record-screen.sh --toggle"), { desc = "[Capture] Start / stop screen recording" })

-- Quick Toggles & Theming
hl.bind(mainMod .. " + SHIFT + B", hl.dsp.exec_cmd(noctCall .. "power-cycle"), { desc = "[Toggle] Cycle power profile (saver / balanced / perf)" })
hl.bind(mainMod .. " + SHIFT + C", hl.dsp.exec_cmd(homeDir .. "/.config/hypr/scripts/quick-hub.sh --toggle-caffeine"), { desc = "[Toggle] Toggle Caffeine (prevent sleep)" })
hl.bind(mainMod .. " + SHIFT + N", hl.dsp.exec_cmd(homeDir .. "/.config/hypr/scripts/quick-hub.sh --toggle-dnd"), { desc = "[Toggle] Toggle Do Not Disturb" })
hl.bind(mainMod .. " + ALT + D",   hl.dsp.exec_cmd(noctCall .. "dock-toggle"), { desc = "[Shell] Toggle floating glass dock" })
hl.bind(mainMod .. " + ALT + E",   hl.dsp.exec_cmd("hyprctl eval 'require(\"config.ecomode\").toggle()'"), { desc = "[Toggle] Toggle Eco Mode (48Hz + low GPU)" })
hl.bind(mainMod .. " + ALT + F",   hl.dsp.exec_cmd(noctCall .. "plugin andiakbar/deskclock:status all \"pomo:toggle\""), { desc = "[Toggle] Start/pause Focus Timer" })
hl.bind(mainMod .. " + ALT + G",   hl.dsp.exec_cmd("hyprctl eval 'require(\"config.glass\").cycle_preset()'"), { desc = "[Toggle] Cycle Look Preset (Crystal / Editorial / Zen / Ink)" })
hl.bind(mainMod .. " + ALT + N",   hl.dsp.exec_cmd(noctCall .. "nightlight-force-toggle"), { desc = "[Toggle] Toggle Night Light (warm screen)" })
hl.bind(mainMod .. " + ALT + T",   hl.dsp.exec_cmd(noctCall .. "theme-mode-toggle"), { desc = "[Toggle] Toggle dark / light theme" })
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd(noctCall .. "panel-toggle wallpaper"), { desc = "[Shell] Open wallpaper picker" })

-- Clipboard
hl.bind(mainMod .. " + V",         hl.dsp.exec_cmd(noctCall .. "panel-toggle clipboard"), { desc = "[Shell] Open clipboard history" })
hl.bind(mainMod .. " + SHIFT + V", hl.dsp.exec_cmd(homeDir .. "/.config/hypr/scripts/quick-hub.sh --snippets"), { desc = "[Shell] Open pinned clipboard snippets" })

-- Notifications
hl.bind(mainMod .. " + A", hl.dsp.exec_cmd("sh -c '" .. noctCall .. "panel-toggle control-center notifications >/dev/null 2>&1 & noctalia msg plugin andiakbar/deskclock:notifs all clear >/dev/null 2>&1'"), { desc = "[Shell] Open notifications panel" })

-------------------------------
---- WORKSPACES & MONITORS ----
-------------------------------

-- Focus on workspaces
for i = 1, NUM_WPM do
    hl.bind(mainMod .. " + " .. i % 10, hl.dsp.focus({ workspace = i }), { desc = "[Workspace] Switch to workspace 1–" .. NUM_WPM })
end

-- Focus on workspace number
-- Absolute
for i = 1, NUM_WPM do
    local key = i % 10
    hl.bind(mainMod .. " + ALT + " .. key, hl.dsp.focus({ workspace = i }), { desc = "[Workspace] Switch to workspace 1–" .. NUM_WPM .. " (absolute)" })
end
-- Relative
for i = 1, NUM_WPM do
    local key = i % 10
    hl.bind(mainMod .. " + CONTROL + " .. key, hl.dsp.focus({ workspace = "m~" .. i }), { desc = "[Workspace] Switch to workspace 1–" .. NUM_WPM .. " (current monitor)" })
end

-- Move to adjacent workspaces and next empty on a given monitor
hl.bind(mainMod .. " + CONTROL + Right", hl.dsp.focus({ workspace = "m+1" }), { desc = "[Workspace] Next workspace (current monitor)" })
hl.bind(mainMod .. " + CONTROL + Left",  hl.dsp.focus({ workspace = "m-1" }), { desc = "[Workspace] Previous workspace (current monitor)" })
hl.bind(mainMod .. " + CONTROL + Down",  hl.dsp.focus({ workspace = "emptym" }), { desc = "[Workspace] Next empty workspace (current monitor)" })

-- Scroll through existing workspaces & monitors
hl.bind(mainMod .. " + mouse_down",           hl.dsp.focus({ workspace = "m-1" }), { desc = "[Workspace] Previous workspace (current monitor)" })
hl.bind(mainMod .. " + mouse_up",             hl.dsp.focus({ workspace = "m+1" }), { desc = "[Workspace] Next workspace (current monitor)" })
hl.bind(mainMod .. " + CONTROL + mouse_up",   hl.dsp.focus({ workspace = "m-1" }), { desc = "[Workspace] Previous workspace (current monitor)" })
hl.bind(mainMod .. " + CONTROL + mouse_down", hl.dsp.focus({ workspace = "m+1" }), { desc = "[Workspace] Next workspace (current monitor)" })

-- Special workspace (scratchpad)
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special" }), { desc = "[Workspace] Move window to scratchpad" })
hl.bind(mainMod .. " + S",         hl.dsp.workspace.toggle_special(), { desc = "[Workspace] Toggle scratchpad overlay" })
hl.bind(mainMod .. " + grave",     function() workflows().toggle_dropterm() end, { desc = "[Workspace] Toggle drop-down Quake terminal" })
hl.bind(mainMod .. " + N",         function() workflows().toggle_notes() end, { desc = "[Workspace] Toggle Quick Notes scratchpad" })
hl.bind(mainMod .. " + ALT + L",   hl.dsp.exec_cmd(homeDir .. "/.config/hypr/scripts/quick-hub.sh --presets"), { desc = "[Workspace] Open workspace layout presets" })
