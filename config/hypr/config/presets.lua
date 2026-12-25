-- Zero-daemon per-workspace layout preset engine for Hyprland 0.57 Lua.
-- Captures mapped, non-hidden, non-pinned windows on the active workspace with relative
-- monitor geometry and sanitized launch commands, persisted in XDG_STATE_HOME so git stays clean.
-- At idle this module keeps ZERO timers and ZERO event hooks active.

local HOME        = os.getenv("HOME") or ""
local STATE_HOME  = os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")
local CACHE_HOME  = os.getenv("XDG_CACHE_HOME") or (HOME .. "/.cache")
local DATA_HOME   = os.getenv("XDG_DATA_HOME") or (HOME .. "/.local/share")
local STATE_DIR   = STATE_HOME .. "/noctalia"
local STATE_FILE  = STATE_DIR .. "/workspace-presets.json"
local DESKTOP_TSV = CACHE_HOME .. "/tonal-desktop-apps.tsv"

local CLEANUP_TIMEOUT_MS = 10000
local FIXUP_DELAY_MS     = 150
local STORE_VERSION      = 1

local DESKTOP_DIRS = {
    DATA_HOME .. "/applications",
    HOME .. "/.local/share/flatpak/exports/share/applications",
    "/usr/local/share/applications",
    "/usr/share/applications",
    "/var/lib/flatpak/exports/share/applications",
}

local CLASS_DESKTOP_ALIASES = {
    ["antigravity-app"]  = { "antigravity" },
    ["antigravity"]      = { "antigravity" },
    ["code"]             = { "code", "code-oss" },
    ["code-oss"]         = { "code-oss", "code" },
    ["zen"]              = { "zen-browser", "zen" },
    ["zen-alpha"]        = { "zen-browser", "zen" },
    ["firefox"]          = { "firefox" },
    ["firefox-esr"]      = { "firefox-esr", "firefox" },
    ["google-chrome"]    = { "google-chrome" },
    ["chromium"]         = { "chromium" },
    ["brave-browser"]    = { "brave-browser", "brave" },
    ["org.kde.dolphin"]  = { "org.kde.dolphin" },
    ["vesktop"]          = { "vesktop" },
    ["discord"]          = { "discord" },
    ["spotify"]          = { "spotify" },
    ["obsidian"]         = { "obsidian" },
    ["kitty"]            = { "kitty" },
    ["alacritty"]        = { "Alacritty", "alacritty" },
    ["foot"]             = { "foot" },
    ["com.mitchellh.ghostty"] = { "com.mitchellh.ghostty", "ghostty" },
}

local TERMINAL_BINS = {
    kitty = true,
    foot = true,
    ghostty = true,
    alacritty = true,
    konsole = true,
    wezterm = true,
    ["wezterm-gui"] = true,
    ["gnome-terminal"] = true,
    ["xfce4-terminal"] = true,
    urxvt = true,
    st = true,
}

local BROWSER_BINS = {
    firefox = true,
    ["firefox-bin"] = true,
    ["firefox-esr"] = true,
    zen = true,
    ["zen-bin"] = true,
    ["zen-browser"] = true,
    chromium = true,
    ["google-chrome"] = true,
    ["google-chrome-stable"] = true,
    brave = true,
    ["brave-browser"] = true,
    vivaldi = true,
    ["vivaldi-bin"] = true,
    librewolf = true,
    floorp = true,
    waterfox = true,
    epiphany = true,
}

local WRAPPER_BINS = {
    gamemoderun = true,
    mangohud = true,
    ["prime-run"] = true,
    ["dbus-run-session"] = true,
}

local DROP_FLAG_PREFIXES = {
    "--sm-client-id",
    "--session",
    "--dbus-activation",
    "--gapplication-service",
    "--ozone-platform",
    "--enable-features",
    "--disable-features",
    "--enable-wayland-ime",
    "--wayland-text-input-version",
    "--crash-dumps-dir",
    "--crashpad",
    "--type=",
    "--renderer-client-id",
    "--field-trial-handle",
    "--shared-files",
    "--single-instance",
    "--listen-on",
    "--start-as=",
}

local DROP_FLAGS_WITH_VALUE = {
    ["--sm-client-id"] = true,
    ["--session"] = true,
    ["--listen-on"] = true,
    ["--crash-dumps-dir"] = true,
    ["--ozone-platform"] = true,
    ["--ozone-platform-hint"] = true,
}

local M = {}

local store = nil
local pending = nil
local pending_hook = nil
local pending_expiry = nil
local pending_fixups = {}

local ARRAY_MT = {}
local function as_array(t)
    return setmetatable(t or {}, ARRAY_MT)
end

-- ============================================================================
-- Minimal pure-Lua JSON encoder / decoder (zero dependencies)
-- ============================================================================

local JSON_ESCAPES = {
    ['"']  = '\\"',
    ['\\'] = '\\\\',
    ['\b'] = '\\b',
    ['\f'] = '\\f',
    ['\n'] = '\\n',
    ['\r'] = '\\r',
    ['\t'] = '\\t',
}

local function json_escape_str(s)
    return '"' .. tostring(s):gsub('[%z\1-\31\\"]', function(c)
        return JSON_ESCAPES[c] or string.format("\\u%04x", c:byte())
    end) .. '"'
end

local function is_json_array(t)
    if getmetatable(t) == ARRAY_MT then return true end
    local n = #t
    if n == 0 then return false end
    local count = 0
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k > n or math.floor(k) ~= k then
            return false
        end
        count = count + 1
    end
    return count == n
end

local function json_encode(val, indent)
    local tv = type(val)
    if val == nil then
        return "null"
    elseif tv == "boolean" then
        return val and "true" or "false"
    elseif tv == "number" then
        if val ~= val or val == math.huge or val == -math.huge then
            return "0"
        end
        if math.type and math.type(val) == "integer" then
            return tostring(val)
        end
        if val == math.floor(val) and math.abs(val) < 1e15 then
            return string.format("%.0f", val)
        end
        return string.format("%.6g", val)
    elseif tv == "string" then
        return json_escape_str(val)
    elseif tv == "table" then
        local lvl = indent or 0
        local pad = string.rep("  ", lvl)
        local child_pad = string.rep("  ", lvl + 1)
        if is_json_array(val) then
            if #val == 0 then return "[]" end
            local parts = {}
            for i = 1, #val do
                parts[i] = child_pad .. json_encode(val[i], lvl + 1)
            end
            return "[\n" .. table.concat(parts, ",\n") .. "\n" .. pad .. "]"
        else
            local keys = {}
            for k in pairs(val) do
                if type(k) == "string" then
                    keys[#keys + 1] = k
                end
            end
            if #keys == 0 then return "{}" end
            table.sort(keys)
            local parts = {}
            for i = 1, #keys do
                local k = keys[i]
                parts[i] = child_pad .. json_escape_str(k) .. ": " .. json_encode(val[k], lvl + 1)
            end
            return "{\n" .. table.concat(parts, ",\n") .. "\n" .. pad .. "}"
        end
    end
    return "null"
end

local function json_decode(str)
    if type(str) ~= "string" then return nil, "not a string" end
    local len = #str
    local pos = 1

    local function skip_ws()
        while pos <= len do
            local b = str:byte(pos)
            if b == 32 or b == 9 or b == 10 or b == 13 then
                pos = pos + 1
            else
                break
            end
        end
    end

    local parse_value

    local function parse_string()
        pos = pos + 1 -- skip opening quote
        local out = {}
        local start = pos
        while pos <= len do
            local b = str:byte(pos)
            if b == 34 then -- '"'
                if pos > start then out[#out + 1] = str:sub(start, pos - 1) end
                pos = pos + 1
                return table.concat(out)
            elseif b == 92 then -- '\'
                if pos > start then out[#out + 1] = str:sub(start, pos - 1) end
                pos = pos + 1
                local esc = str:sub(pos, pos)
                if esc == '"' or esc == "\\" or esc == "/" then
                    out[#out + 1] = esc
                    pos = pos + 1
                elseif esc == "b" then out[#out + 1] = "\b"; pos = pos + 1
                elseif esc == "f" then out[#out + 1] = "\f"; pos = pos + 1
                elseif esc == "n" then out[#out + 1] = "\n"; pos = pos + 1
                elseif esc == "r" then out[#out + 1] = "\r"; pos = pos + 1
                elseif esc == "t" then out[#out + 1] = "\t"; pos = pos + 1
                elseif esc == "u" then
                    local hex = str:sub(pos + 1, pos + 4)
                    local cp = tonumber(hex, 16)
                    if not cp then error("invalid unicode escape") end
                    pos = pos + 5
                    -- Surrogate pair support
                    if cp >= 0xD800 and cp <= 0xDBFF and str:sub(pos, pos + 1) == "\\u" then
                        local lo = tonumber(str:sub(pos + 2, pos + 5), 16)
                        if lo and lo >= 0xDC00 and lo <= 0xDFFF then
                            cp = 0x10000 + ((cp - 0xD800) * 0x400) + (lo - 0xDC00)
                            pos = pos + 6
                        end
                    end
                    out[#out + 1] = utf8 and utf8.char(cp) or string.char(cp < 128 and cp or 63)
                else
                    error("invalid escape: " .. esc)
                end
                start = pos
            else
                pos = pos + 1
            end
        end
        error("unterminated string")
    end

    local function parse_number()
        local num_str = str:match("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
        if not num_str or #num_str == 0 then error("invalid number at " .. pos) end
        local n = tonumber(num_str)
        if not n then error("bad number: " .. num_str) end
        pos = pos + #num_str
        return n
    end

    local function parse_array()
        pos = pos + 1 -- skip '['
        local arr = as_array({})
        skip_ws()
        if str:byte(pos) == 93 then -- ']'
            pos = pos + 1
            return arr
        end
        local idx = 1
        while true do
            skip_ws()
            arr[idx] = parse_value()
            idx = idx + 1
            skip_ws()
            local b = str:byte(pos)
            if b == 93 then
                pos = pos + 1
                return arr
            elseif b == 44 then
                pos = pos + 1
            else
                error("expected ',' or ']' at " .. pos)
            end
        end
    end

    local function parse_object()
        pos = pos + 1 -- skip '{'
        local obj = {}
        skip_ws()
        if str:byte(pos) == 125 then -- '}'
            pos = pos + 1
            return obj
        end
        while true do
            skip_ws()
            if str:byte(pos) ~= 34 then error("expected string key at " .. pos) end
            local k = parse_string()
            skip_ws()
            if str:byte(pos) ~= 58 then error("expected ':' at " .. pos) end
            pos = pos + 1
            skip_ws()
            obj[k] = parse_value()
            skip_ws()
            local b = str:byte(pos)
            if b == 125 then
                pos = pos + 1
                return obj
            elseif b == 44 then
                pos = pos + 1
            else
                error("expected ',' or '}' at " .. pos)
            end
        end
    end

    parse_value = function()
        skip_ws()
        local b = str:byte(pos)
        if b == 34 then return parse_string()
        elseif b == 123 then return parse_object()
        elseif b == 91 then return parse_array()
        elseif b == 116 and str:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
        elseif b == 102 and str:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
        elseif b == 110 and str:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
        elseif b == 45 or (b and b >= 48 and b <= 57) then return parse_number()
        else error("unexpected token at " .. pos)
        end
    end

    local ok, res = pcall(parse_value)
    if not ok then return nil, res end
    return res
end

-- ============================================================================
-- Helpers
-- ============================================================================

local function trim(s)
    if type(s) ~= "string" then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function sh_quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function sh_token(s)
    local str = tostring(s)
    if str == "" then return "''" end
    if str:match("^[A-Za-z0-9._/:=@+,%%-]+$") then
        return str
    end
    return sh_quote(str)
end

local function round4(n)
    return math.floor(n * 10000 + 0.5) / 10000
end

local function clamp(n, lo, hi)
    if n < lo then return lo end
    if n > hi then return hi end
    return n
end

local function osd(icon, text, notify)
    if notify == false then return end
    hl.exec_cmd("noctalia msg osd-show " .. sh_quote(icon) .. " " .. sh_quote(text) .. " >/dev/null 2>&1")
end

local function strip_name_prefix(s)
    if not s or s == "" then return "" end
    if s:sub(1, 5) == "name:" then return s:sub(6) end
    return s
end

local function sanitize_preset_name(name)
    local clean = trim(tostring(name or ""):gsub("[%z\1-\31\127]", ""))
    if clean == "" then return nil end
    if #clean > 64 then clean = trim(clean:sub(1, 64)) end
    return clean ~= "" and clean or nil
end

local function file_readable(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

-- ============================================================================
-- Persistence (lazy-loaded, atomic write)
-- ============================================================================

local function empty_store()
    return { version = STORE_VERSION, presets = {} }
end

local function ensure_loaded(force)
    if store and not force then return store end
    local f = io.open(STATE_FILE, "r")
    if not f then
        store = empty_store()
        return store
    end
    local raw = f:read("*a")
    f:close()
    if not raw or trim(raw) == "" then
        store = empty_store()
        return store
    end
    local decoded = json_decode(raw)
    if type(decoded) ~= "table" or type(decoded.presets) ~= "table" then
        store = empty_store()
        return store
    end
    for _, preset in pairs(decoded.presets) do
        if type(preset) == "table" and type(preset.windows) == "table" then
            as_array(preset.windows)
        end
    end
    store = decoded
    store.version = store.version or STORE_VERSION
    return store
end

local function save_store()
    local data = ensure_loaded()
    local payload = json_encode(data, 0) .. "\n"
    local tmp = STATE_FILE .. ".tmp"
    local f = io.open(tmp, "w")
    if not f then
        os.execute("mkdir -p " .. sh_quote(STATE_DIR))
        f = io.open(tmp, "w")
    end
    if not f then return false, "unable to open state file" end
    f:write(payload)
    f:close()
    local ok, err = os.rename(tmp, STATE_FILE)
    if not ok then
        os.remove(tmp)
        return false, err or "rename failed"
    end
    return true
end

-- ============================================================================
-- Launch command resolution (/proc/<pid>/cmdline + .desktop fallback)
-- ============================================================================

local function basename(path)
    if not path or path == "" then return "" end
    return path:match("([^/]+)$") or path
end

local function parse_desktop_exec(raw)
    if not raw or raw == "" then return nil end
    local tokens = {}
    local cur = {}
    local in_quote = nil
    local i, len = 1, #raw
    while i <= len do
        local c = raw:sub(i, i)
        if in_quote then
            if c == "\\" and in_quote == '"' and i < len then
                i = i + 1
                cur[#cur + 1] = raw:sub(i, i)
            elseif c == in_quote then
                in_quote = nil
            else
                cur[#cur + 1] = c
            end
        else
            if c == '"' or c == "'" then
                in_quote = c
            elseif c == "\\" and i < len then
                i = i + 1
                cur[#cur + 1] = raw:sub(i, i)
            elseif c:match("%s") then
                if #cur > 0 then
                    tokens[#tokens + 1] = table.concat(cur)
                    cur = {}
                end
            else
                cur[#cur + 1] = c
            end
        end
        i = i + 1
    end
    if #cur > 0 then tokens[#tokens + 1] = table.concat(cur) end

    -- Strip uwsm wrapper if already embedded in Exec=
    local idx = 1
    if tokens[idx] and (basename(tokens[idx]) == "uwsm" or basename(tokens[idx]) == "uwsm-app") then
        idx = idx + 1
        if tokens[idx] == "app" then idx = idx + 1 end
        if tokens[idx] == "--" then idx = idx + 1 end
    end

    local cleaned = {}
    for j = idx, #tokens do
        local tok = tokens[j]
        -- Strip XDG desktop entry field codes (%f, %F, %u, %U, %i, %c, %k, etc.)
        if not tok:match("^%%[fFuUdDnNickvm]$") then
            tok = tok:gsub("%%%%", "%%")
            tok = tok:gsub("%%[fFuUdDnNickvm]", "")
            tok = trim(tok)
            if tok ~= "" then
                cleaned[#cleaned + 1] = sh_token(tok)
            end
        end
    end
    if #cleaned == 0 then return nil end
    return table.concat(cleaned, " ")
end

local function read_desktop_exec_from_file(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local in_main = false
    local exec_val = nil
    for line in f:lines() do
        local s = trim(line)
        if s ~= "" and s:sub(1, 1) ~= "#" then
            if s:sub(1, 1) == "[" and s:sub(-1) == "]" then
                if in_main then break end
                in_main = (s == "[Desktop Entry]")
            elseif in_main then
                local k, v = s:match("^([^=]+)=(.*)$")
                if k and trim(k) == "Exec" then
                    exec_val = trim(v)
                    break
                end
            end
        end
    end
    f:close()
    return parse_desktop_exec(exec_val)
end

local function desktop_candidates(cls, initial_cls)
    local out = {}
    local seen = {}
    local function add(id)
        if not id or id == "" then return end
        if id:find("/", 1, true) or id:find("..", 1, true) then return end
        if not seen[id] then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    local function add_variants(raw)
        if not raw or raw == "" then return end
        local lower = raw:lower()
        local aliases = CLASS_DESKTOP_ALIASES[lower] or CLASS_DESKTOP_ALIASES[raw]
        if aliases then
            for _, a in ipairs(aliases) do add(a) end
        end
        add(raw)
        add(lower)
        local stripped = lower:gsub("%-app$", ""):gsub("%.exe$", "")
        if stripped ~= lower then add(stripped) end
    end
    add_variants(initial_cls)
    add_variants(cls)
    return out
end

local function lookup_desktop_exec(cls, initial_cls)
    local candidates = desktop_candidates(cls, initial_cls)
    for _, id in ipairs(candidates) do
        for _, dir in ipairs(DESKTOP_DIRS) do
            local path = dir .. "/" .. id .. ".desktop"
            local cmd = read_desktop_exec_from_file(path)
            if cmd then return cmd end
        end
    end

    -- Fallback: check Quick Hub's cached desktop TSV (visible\tname\tapp_id\twm_class\texec)
    local f = io.open(DESKTOP_TSV, "r")
    if not f then return nil end
    local c1 = (initial_cls or ""):lower()
    local c2 = (cls or ""):lower()
    local c1_base = c1:gsub("%-app$", "")
    local c2_base = c2:gsub("%-app$", "")
    local matched_exec = nil
    for line in f:lines() do
        local _, _, app_id, wm_class, exec_raw = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
        if app_id and exec_raw and exec_raw ~= "" then
            local aid = app_id:lower()
            local wmc = (wm_class or ""):lower()
            if (c1 ~= "" and (wmc == c1 or aid == c1 or aid == c1_base)) or
               (c2 ~= "" and (wmc == c2 or aid == c2 or aid == c2_base)) then
                matched_exec = parse_desktop_exec(exec_raw)
                if matched_exec then break end
            end
        end
    end
    f:close()
    return matched_exec
end

local function read_proc_cmdline(pid)
    if not pid or pid <= 1 then return nil end
    local f = io.open("/proc/" .. tostring(math.floor(pid)) .. "/cmdline", "rb")
    if not f then return nil end
    local raw = f:read("*a")
    f:close()
    if not raw or raw == "" then return nil end
    local argv = {}
    local start = 1
    local len = #raw
    while start <= len do
        local nul = raw:find("\0", start, true)
        local tok = nul and raw:sub(start, nul - 1) or raw:sub(start)
        if tok ~= "" then argv[#argv + 1] = tok end
        if not nul then break end
        start = nul + 1
    end
    if #argv == 0 then return nil end
    return argv
end

local function is_dropped_flag(arg)
    for i = 1, #DROP_FLAG_PREFIXES do
        local p = DROP_FLAG_PREFIXES[i]
        if arg == p or arg:sub(1, #p) == p then
            return true
        end
    end
    return false
end

local function is_runtime_or_sandbox(bin, full_path)
    local b = bin:lower()
    if b == "bwrap" or b == "flatpak-spawn" or b == "xdg-dbus-proxy" then return true end
    if full_path and full_path:sub(1, 5) == "/app/" then return true end
    if b:match("^electron") or b == "node" or b == "java" or b:match("^python%d") or b == "python" then
        return true
    end
    return false
end

local function has_electron_flags(argv)
    for i = 2, #argv do
        local a = argv[i]
        if a:sub(1, 7) == "--type=" or a:sub(1, 16) == "--ozone-platform" or a:sub(1, 17) == "--enable-features" then
            return true
        end
    end
    return false
end

local function resolve_command(w)
    local cls = w.class or ""
    local initial_cls = w.initial_class or ""
    local argv = read_proc_cmdline(w.pid)

    if argv and #argv > 0 then
        -- Strip uwsm / env / wrapper prefixes
        local i = 1
        while i <= #argv do
            local b = basename(argv[i])
            if b == "uwsm" or b == "uwsm-app" then
                i = i + 1
                if argv[i] == "app" then i = i + 1 end
                if argv[i] == "--" then i = i + 1 end
            elseif b == "env" then
                i = i + 1
                while i <= #argv and (argv[i]:match("^[A-Za-z_][A-Za-z0-9_]*=") or argv[i] == "-u") do
                    i = i + (argv[i] == "-u" and 2 or 1)
                end
            elseif WRAPPER_BINS[b] then
                i = i + 1
            else
                break
            end
        end

        local prog = argv[i]
        if prog and prog ~= "" then
            prog = prog:gsub(" %(deleted%)$", "")
            local bin = basename(prog)
            local bin_lower = bin:lower()

            -- Browsers & Electron / runtime wrappers: prefer .desktop Exec
            if BROWSER_BINS[bin_lower] or is_runtime_or_sandbox(bin, prog) or has_electron_flags(argv) then
                local desk = lookup_desktop_exec(cls, initial_cls)
                if desk then return desk end
                if BROWSER_BINS[bin_lower] then
                    return sh_token(prog)
                end
                if is_runtime_or_sandbox(bin, prog) then
                    -- Keep runtime + first non-flag script if readable, otherwise skip raw sandbox
                    if bin_lower ~= "bwrap" and prog:sub(1, 5) ~= "/app/" then
                        local script = argv[i + 1]
                        if script and script:sub(1, 1) ~= "-" and file_readable(script) then
                            return sh_token(prog) .. " " .. sh_token(script)
                        end
                    end
                    return ""
                end
                return sh_token(prog)
            end

            -- Terminals: preserve -e / command args cleanly, drop daemon/session flags
            if TERMINAL_BINS[bin_lower] then
                local parts = { sh_token(bin) }
                local j = i + 1
                local passthrough = false
                while j <= #argv do
                    local a = argv[j]
                    if passthrough then
                        parts[#parts + 1] = sh_token(a)
                    elseif a == "-e" or a == "--" then
                        parts[#parts + 1] = sh_token(a)
                        passthrough = true
                    elseif DROP_FLAGS_WITH_VALUE[a] then
                        j = j + 1
                    elseif not is_dropped_flag(a) and a ~= "-1" then
                        parts[#parts + 1] = sh_token(a)
                    end
                    j = j + 1
                end
                return table.concat(parts, " ")
            end

            -- Native apps: sanitize transient flags; prefer .desktop if cmdline has no extra args
            local extra = {}
            local j = i + 1
            while j <= #argv do
                local a = argv[j]
                if DROP_FLAGS_WITH_VALUE[a] then
                    j = j + 1
                elseif not is_dropped_flag(a) then
                    extra[#extra + 1] = sh_token(a)
                end
                j = j + 1
            end

            if #extra == 0 then
                local desk = lookup_desktop_exec(cls, initial_cls)
                if desk then return desk end
            end

            local parts = { sh_token(prog) }
            for k = 1, #extra do parts[#parts + 1] = extra[k] end
            return table.concat(parts, " ")
        end
    end

    return lookup_desktop_exec(cls, initial_cls) or ""
end

local function sanitize_launch_cmd(cmd)
    if type(cmd) ~= "string" then return nil end
    local clean = trim(cmd)
    if clean == "" or clean:find("[%z\1-\31\127]") then return nil end
    clean = clean:gsub("^uwsm%s+app%s+%-%-%s+", "")
    clean = clean:gsub("^uwsm%-app%s+%-%-%s+", "")
    clean = trim(clean)
    return clean ~= "" and clean or nil
end

-- ============================================================================
-- Monitor geometry & window placement
-- ============================================================================

local function monitor_area(mon)
    local scale = (mon and mon.scale and mon.scale > 0) and mon.scale or 1
    local raw_w = (mon and mon.width) or 1920
    local raw_h = (mon and mon.height) or 1080
    local t = (mon and mon.transform) or 0
    if t == 1 or t == 3 or t == 5 or t == 7 then
        raw_w, raw_h = raw_h, raw_w
    end
    local mw = raw_w / scale
    local mh = raw_h / scale
    local res = (mon and mon.reserved) or {}
    local left   = res.left   or res[1] or 0
    local top    = res.top    or res[2] or 0
    local right  = res.right  or res[3] or 0
    local bottom = res.bottom or res[4] or 0
    return {
        x = ((mon and mon.x) or 0) + left,
        y = ((mon and mon.y) or 0) + top,
        w = math.max(1, mw - left - right),
        h = math.max(1, mh - top - bottom),
    }
end

local function ws_selector(ws_id, ws_name)
    if type(ws_id) == "number" and ws_id > 0 then
        return ws_id
    end
    local clean = strip_name_prefix(ws_name)
    if clean ~= "" then
        return "name:" .. clean
    end
    return 1
end

local function apply_window_layout(w, entry, area)
    if not w then return end
    local cur_fs = w.fullscreen or 0
    local target_fs = entry.fullscreen or 0
    local target_fsc = entry.fullscreen_client or 0

    if cur_fs ~= 0 and target_fs == 0 then
        hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = w }))
    end

    if entry.floating then
        if not w.floating then
            hl.dispatch(hl.dsp.window.float({ action = "on", window = w }))
        end
        local rw = clamp(tonumber(entry.rw) or 0.5, 0.08, 1.0)
        local rh = clamp(tonumber(entry.rh) or 0.5, 0.08, 1.0)
        local rx = clamp(tonumber(entry.rx) or 0.25, 0.0, 1.0)
        local ry = clamp(tonumber(entry.ry) or 0.25, 0.0, 1.0)
        local tw = math.max(120, math.floor(area.w * rw + 0.5))
        local th = math.max(80,  math.floor(area.h * rh + 0.5))
        local max_x = area.x + math.max(0, area.w - tw)
        local max_y = area.y + math.max(0, area.h - th)
        local tx = math.floor(clamp(area.x + area.w * rx, area.x, max_x) + 0.5)
        local ty = math.floor(clamp(area.y + area.h * ry, area.y, max_y) + 0.5)
        hl.dispatch(hl.dsp.window.resize({ x = tw, y = th, window = w }))
        hl.dispatch(hl.dsp.window.move({ x = tx, y = ty, relative = false, window = w }))
    else
        if w.floating then
            hl.dispatch(hl.dsp.window.float({ action = "off", window = w }))
        end
    end

    if target_fs ~= 0 or target_fsc ~= 0 then
        hl.dispatch(hl.dsp.window.fullscreen_state({
            internal = target_fs,
            client = target_fsc,
            window = w,
        }))
    end
end

local function class_matches(w, entry)
    local wc  = w.class or ""
    local wic = w.initial_class or ""
    local ec  = entry.class or ""
    local eic = entry.initial_class or ""
    if ec ~= "" and (wc == ec or wic == ec) then return true end
    if eic ~= "" and (wic == eic or wc == eic) then return true end
    local wcl, wicl = wc:lower(), wic:lower()
    local ecl, eicl = ec:lower(), eic:lower()
    if ecl ~= "" and (wcl == ecl or wicl == ecl) then return true end
    if eicl ~= "" and (wicl == eicl or wcl == eicl) then return true end
    return false
end

local function cmd_matches_window(w, entry)
    if class_matches(w, entry) then return true end
    local cmd = entry.cmd or ""
    local first = cmd:match("^'([^']+)'") or cmd:match("^(%S+)")
    if not first or first == "" then return false end
    local bin = basename(first):lower()
    if bin == "" then return false end
    local wc = (w.class or ""):lower()
    local wic = (w.initial_class or ""):lower()
    return wc == bin or wic == bin or wc:gsub("%-app$", "") == bin or wic:gsub("%-app$", "") == bin
end

-- ============================================================================
-- Short-lived restore session (auto-cleans within 10s -> ZERO idle hooks/timers)
-- ============================================================================

local function cleanup_pending()
    pending = nil
    if pending_hook then
        pcall(function() pending_hook:remove() end)
        pending_hook = nil
    end
    if pending_expiry then
        pcall(function() pending_expiry:set_enabled(false) end)
        pending_expiry = nil
    end
    for i = 1, #pending_fixups do
        pcall(function() pending_fixups[i]:set_enabled(false) end)
    end
    pending_fixups = {}
end

local function adopt_opened_window(w)
    local p = pending
    if not p or not w or w.pinned then return end
    local addr = w.address
    if not addr or p.known_addrs[addr] then return end

    local matched_idx = nil
    for i = 1, #p.entries do
        if cmd_matches_window(w, p.entries[i]) then
            matched_idx = i
            break
        end
    end
    if not matched_idx then return end

    local entry = table.remove(p.entries, matched_idx)
    p.known_addrs[addr] = true

    local target_sel = p.target_sel
    local target_ws_id = p.target_ws_id
    local area = p.area

    local t
    t = hl.timer(function()
        for i = 1, #pending_fixups do
            if pending_fixups[i] == t then
                table.remove(pending_fixups, i)
                break
            end
        end
        local cur = hl.get_window("address:" .. addr)
        if not cur then return end
        if not cur.workspace or cur.workspace.id ~= target_ws_id then
            hl.dispatch(hl.dsp.window.move({ workspace = target_sel, follow = false, window = cur }))
        end
        apply_window_layout(cur, entry, area)
    end, { timeout = FIXUP_DELAY_MS, type = "oneshot" })
    pending_fixups[#pending_fixups + 1] = t

    if #p.entries == 0 then
        -- All expected windows matched: remove event hook and expiry timer immediately.
        pending = nil
        if pending_hook then
            pcall(function() pending_hook:remove() end)
            pending_hook = nil
        end
        if pending_expiry then
            pcall(function() pending_expiry:set_enabled(false) end)
            pending_expiry = nil
        end
    end
end

local function start_pending_watch(entries, target_sel, target_ws_id, area, known_addrs)
    cleanup_pending()
    pending = {
        entries = entries,
        target_sel = target_sel,
        target_ws_id = target_ws_id,
        area = area,
        known_addrs = known_addrs,
    }
    pending_hook = hl.on("window.open", function(w)
        if not pending or not w then return end
        local wc = w.class or ""
        local wic = w.initial_class or ""
        if wc == "" and wic == "" and w.address then
            local addr = w.address
            local dt
            dt = hl.timer(function()
                for i = 1, #pending_fixups do
                    if pending_fixups[i] == dt then
                        table.remove(pending_fixups, i)
                        break
                    end
                end
                local cur = hl.get_window("address:" .. addr)
                if cur then adopt_opened_window(cur) end
            end, { timeout = 120, type = "oneshot" })
            pending_fixups[#pending_fixups + 1] = dt
            return
        end
        adopt_opened_window(w)
    end)
    pending_expiry = hl.timer(function()
        cleanup_pending()
    end, { timeout = CLEANUP_TIMEOUT_MS, type = "oneshot" })
end

-- ============================================================================
-- Public Lua API
-- ============================================================================

function M.state_path()
    return STATE_FILE
end

function M.is_restoring()
    return pending ~= nil
end

function M.save(name, opts)
    local notify = not (opts and opts.notify == false)
    local clean_name = sanitize_preset_name(name)
    if not clean_name then
        osd("alert-triangle", "Preset: Invalid name", notify)
        return false, "invalid preset name"
    end

    local mon = hl.get_active_monitor()
    local ws = mon and (hl.get_active_workspace(mon) or mon.active_workspace)
    if not mon or not ws then
        osd("alert-triangle", "Preset: No active workspace", notify)
        return false, "no active workspace"
    end
    if ws.special then
        osd("alert-triangle", "Preset: Cannot save scratchpad", notify)
        return false, "special workspace not supported"
    end

    local area = monitor_area(mon)
    local raw_windows = (hl.get_workspace_windows and hl.get_workspace_windows(ws)) or hl.get_windows() or {}
    local captured = {}
    for _, w in ipairs(raw_windows) do
        if w and w.mapped and not w.hidden and not w.pinned and w.workspace and w.workspace.id == ws.id then
            captured[#captured + 1] = w
        end
    end

    if #captured == 0 then
        osd("alert-triangle", "Preset: Workspace is empty", notify)
        return false, "no windows on active workspace"
    end

    -- Deterministic ordering: tiled windows top-to-bottom/left-to-right, then floating windows
    table.sort(captured, function(a, b)
        if (a.floating == true) ~= (b.floating == true) then
            return not a.floating
        end
        if not a.floating then
            local ay, by = (a.at and a.at.y) or 0, (b.at and b.at.y) or 0
            if ay ~= by then return ay < by end
            local ax, bx = (a.at and a.at.x) or 0, (b.at and b.at.x) or 0
            if ax ~= bx then return ax < bx end
        end
        return (a.focus_history_id or 0) > (b.focus_history_id or 0)
    end)

    local entries = as_array({})
    for i = 1, #captured do
        local w = captured[i]
        local ax = (w.at and w.at.x) or area.x
        local ay = (w.at and w.at.y) or area.y
        local sw = (w.size and w.size.x) or area.w
        local sh = (w.size and w.size.y) or area.h
        entries[i] = {
            class = w.class or "",
            initial_class = w.initial_class or "",
            title = (w.title or ""):sub(1, 120),
            cmd = resolve_command(w),
            floating = w.floating == true,
            fullscreen = w.fullscreen or 0,
            fullscreen_client = w.fullscreen_client or 0,
            rx = round4(clamp((ax - area.x) / area.w, 0, 1)),
            ry = round4(clamp((ay - area.y) / area.h, 0, 1)),
            rw = round4(clamp(sw / area.w, 0.05, 1)),
            rh = round4(clamp(sh / area.h, 0.05, 1)),
        }
    end

    local data = ensure_loaded()
    local preset = {
        name = clean_name,
        workspace_id = ws.id,
        workspace_name = strip_name_prefix(ws.name),
        saved_at = os.time(),
        windows = entries,
    }
    data.presets[clean_name] = preset

    local ok, err = save_store()
    if not ok then
        osd("alert-triangle", "Preset: Save failed", notify)
        return false, err
    end

    local win_word = #entries == 1 and "window" or "windows"
    osd("layout-grid", string.format("Saved '%s' (%d %s)", clean_name, #entries, win_word), notify)
    return true, preset
end

function M.restore(name, opts)
    local notify = not (opts and opts.notify == false)
    local mode = (opts and (opts.mode or opts.workspace)) or "current"
    local clean_name = sanitize_preset_name(name)
    local data = ensure_loaded()
    local preset = clean_name and data.presets[clean_name]
    if not preset then
        osd("alert-triangle", "Preset not found", notify)
        return false, "preset not found"
    end

    local mon = hl.get_active_monitor()
    local target_sel, target_ws_id
    if mode == "saved" then
        target_sel = ws_selector(preset.workspace_id, preset.workspace_name)
        hl.dispatch(hl.dsp.focus({ workspace = target_sel }))
        mon = hl.get_active_monitor() or mon
        local active_ws = mon and (hl.get_active_workspace(mon) or mon.active_workspace)
        target_ws_id = (active_ws and active_ws.id) or preset.workspace_id
    else
        local active_ws = mon and (hl.get_active_workspace(mon) or mon.active_workspace)
        if not active_ws then
            osd("alert-triangle", "Preset: No active workspace", notify)
            return false, "no active workspace"
        end
        target_ws_id = active_ws.id
        target_sel = ws_selector(active_ws.id, active_ws.name)
    end

    local area = monitor_area(mon)
    local all_windows = hl.get_windows() or {}
    local eligible = {}
    local known_addrs = {}
    for _, w in ipairs(all_windows) do
        if w and w.address then
            known_addrs[w.address] = true
            if w.mapped and not w.hidden and not w.pinned and w.workspace and not w.workspace.special then
                eligible[#eligible + 1] = w
            end
        end
    end

    local used_addrs = {}
    local to_launch = {}
    local reused_count = 0
    local skipped_count = 0

    for _, entry in ipairs(preset.windows or {}) do
        -- Prefer an already-open matching window on the target workspace first
        local best = nil
        for _, w in ipairs(eligible) do
            if not used_addrs[w.address] and class_matches(w, entry) then
                if w.workspace and w.workspace.id == target_ws_id then
                    best = w
                    break
                elseif not best then
                    best = w
                end
            end
        end

        if best then
            used_addrs[best.address] = true
            if not best.workspace or best.workspace.id ~= target_ws_id then
                hl.dispatch(hl.dsp.window.move({ workspace = target_sel, follow = false, window = best }))
            end
            apply_window_layout(best, entry, area)
            reused_count = reused_count + 1
        else
            local cmd = sanitize_launch_cmd(entry.cmd)
            if cmd then
                to_launch[#to_launch + 1] = { entry = entry, cmd = cmd }
            else
                skipped_count = skipped_count + 1
            end
        end
    end

    local launched_count = #to_launch
    if launched_count > 0 then
        local expected = {}
        for i = 1, launched_count do
            expected[i] = to_launch[i].entry
        end
        start_pending_watch(expected, target_sel, target_ws_id, area, known_addrs)
        for i = 1, launched_count do
            hl.exec_cmd("uwsm app -- " .. to_launch[i].cmd)
        end
    end

    local detail
    if reused_count > 0 and launched_count > 0 then
        detail = string.format("%d reused, %d launched", reused_count, launched_count)
    elseif launched_count > 0 then
        detail = string.format("%d launched", launched_count)
    elseif reused_count > 0 then
        detail = string.format("%d reused", reused_count)
    else
        detail = "nothing to restore"
    end
    osd("layout-grid", string.format("Preset '%s' · %s", clean_name, detail), notify)
    return true, { reused = reused_count, launched = launched_count, skipped = skipped_count }
end

function M.list()
    local data = ensure_loaded()
    local names = {}
    for name in pairs(data.presets) do
        names[#names + 1] = name
    end
    table.sort(names, function(a, b)
        local pa, pb = data.presets[a], data.presets[b]
        local ta = (pa and pa.saved_at) or 0
        local tb = (pb and pb.saved_at) or 0
        if ta ~= tb then return ta > tb end
        return a:lower() < b:lower()
    end)
    local out = {}
    for i = 1, #names do
        local p = data.presets[names[i]]
        local classes = {}
        local seen = {}
        for _, w in ipairs(p.windows or {}) do
            local c = (w.class ~= "" and w.class) or (w.initial_class or "")
            if c ~= "" and not seen[c] then
                seen[c] = true
                classes[#classes + 1] = c
            end
        end
        out[i] = {
            name = p.name or names[i],
            workspace_id = p.workspace_id,
            workspace_name = p.workspace_name or "",
            saved_at = p.saved_at or 0,
            count = #(p.windows or {}),
            classes = classes,
            windows = p.windows or {},
        }
    end
    return out
end

function M.get(name)
    local clean_name = sanitize_preset_name(name)
    if not clean_name then return nil end
    local data = ensure_loaded()
    return data.presets[clean_name]
end

function M.rename(old_name, new_name, opts)
    local notify = not (opts and opts.notify == false)
    local clean_old = sanitize_preset_name(old_name)
    local clean_new = sanitize_preset_name(new_name)
    if not clean_old or not clean_new then
        osd("alert-triangle", "Preset: Invalid name", notify)
        return false, "invalid preset name"
    end
    if clean_old == clean_new then
        return true
    end
    local data = ensure_loaded()
    local preset = data.presets[clean_old]
    if not preset then
        osd("alert-triangle", "Preset not found", notify)
        return false, "preset not found"
    end
    if data.presets[clean_new] then
        osd("alert-triangle", "Preset '" .. clean_new .. "' already exists", notify)
        return false, "target preset already exists"
    end
    preset.name = clean_new
    data.presets[clean_new] = preset
    data.presets[clean_old] = nil
    local ok, err = save_store()
    if not ok then
        osd("alert-triangle", "Preset: Rename failed", notify)
        return false, err
    end
    osd("layout-grid", string.format("Renamed '%s' → '%s'", clean_old, clean_new), notify)
    return true
end

function M.delete(name, opts)
    local notify = not (opts and opts.notify == false)
    local clean_name = sanitize_preset_name(name)
    local data = ensure_loaded()
    if not clean_name or not data.presets[clean_name] then
        osd("alert-triangle", "Preset not found", notify)
        return false, "preset not found"
    end
    data.presets[clean_name] = nil
    local ok, err = save_store()
    if not ok then
        osd("alert-triangle", "Preset: Delete failed", notify)
        return false, err
    end
    osd("trash", string.format("Deleted preset '%s'", clean_name), notify)
    return true
end

-- Expose JSON helpers for unit testing / diagnostics if needed
M._json_encode = json_encode
M._json_decode = json_decode

return M
