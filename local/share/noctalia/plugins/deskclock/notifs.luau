--!nonstrict
-- Tracks unread notifications per app by watching the Notifications D-Bus traffic.
-- Noctalia exposes no unread list to plugins, so ids come from Notify replies.

local notifs = {}   -- notification id -> app key
local appInfo = {}  -- app key -> { name, desktopEntry, icon }
local appInfoCount = 0
local order = {}    -- app keys, oldest first
local pending = {}  -- "<caller>#<serial>" -> { app, icon candidates, ts }
local iconCache = {}
local iconCacheCount = 0
local PENDING_TTL_MS = 15000
local ICON_CACHE_MAX = 128
local APP_INFO_MAX = 64

local current = nil -- message being parsed
local RESOLVER = noctalia.pluginDir() .. "/resolve-icon.sh"
local lastUnreadCsv = nil
local lastAppsSig = nil

local publish

local PENDING_MAX = 64

local function prunePending()
  local cutoff = noctalia.nowMs() - PENDING_TTL_MS
  local count = 0
  for k, entry in pairs(pending) do
    if (entry.ts or 0) < cutoff then
      pending[k] = nil
    else
      count += 1
    end
  end
  if count >= PENDING_MAX then
    pending = {}
  end
end

local function pruneAppInfo()
  if appInfoCount < APP_INFO_MAX then
    return
  end
  local active = {}
  for _, k in pairs(notifs) do
    active[k] = true
  end
  for _, k in ipairs(order) do
    active[k] = true
  end
  for k, _ in pairs(appInfo) do
    if not active[k] then
      appInfo[k] = nil
      appInfoCount -= 1
    end
  end
end

-- appIconPath scans the filesystem synchronously and blows the callback budget, so resolve in a subprocess
local function resolveIcon(key, candidates, idx, skipSyncPublish)
  idx = idx or 1
  local c = candidates[idx]
  if c == nil then
    return
  end
  if c == "" then
    resolveIcon(key, candidates, idx + 1, skipSyncPublish)
    return
  end
  local cached = iconCache[c]
  if cached ~= nil then
    if cached then
      if appInfo[key] then
        appInfo[key].icon = cached
      end
      if not skipSyncPublish then
        publish()
      end
    else
      resolveIcon(key, candidates, idx + 1, skipSyncPublish)
    end
    return
  end
  noctalia.runAsync({ "bash", RESOLVER, c }, function(result)
    if appInfo[key] == nil then
      return
    end
    local path = noctalia.string.trim(result.stdout or "")
    if iconCacheCount >= ICON_CACHE_MAX then
      iconCache = {}
      iconCacheCount = 0
    end
    if iconCache[c] == nil then
      iconCacheCount += 1
    end
    iconCache[c] = path ~= "" and path or false
    if path ~= "" then
      appInfo[key].icon = path
      publish()
    else
      resolveIcon(key, candidates, idx + 1, false)
    end
  end)
end

local function syncHyprUnread(keys)
  local safe = {}
  for _, k in ipairs(keys) do
    local cleaned = string.gsub(tostring(k), "[^%w%._%-]", "")
    if cleaned ~= "" then
      table.insert(safe, cleaned)
    end
  end
  local csv = table.concat(safe, ",")
  if csv == lastUnreadCsv then
    return
  end
  lastUnreadCsv = csv
  local expr = string.format(
    'local m = package.loaded["config.deskclock"]; if m and m.set_unread_keys then m.set_unread_keys("%s") end',
    csv
  )
  noctalia.runAsync({ "hyprctl", "eval", expr })
end

function publish()
  local counts = {}
  for _, k in pairs(notifs) do
    counts[k] = (counts[k] or 0) + 1
  end
  local seen, nextOrder, list, keys, sigParts = {}, {}, {}, {}, {}
  local n = 0
  for _, key in ipairs(order) do
    local c = counts[key]
    local info = c and appInfo[key] or nil
    if info and not seen[key] then
      seen[key] = true
      n += 1
      nextOrder[n] = key
      keys[n] = key
      list[n] = {
        key = key,
        name = info.name,
        desktopEntry = info.desktopEntry,
        icon = info.icon,
        count = c,
      }
      sigParts[n] = key
        .. "\001" .. (info.name or "")
        .. "\001" .. (info.desktopEntry or "")
        .. "\001" .. (info.icon or "")
        .. "\001" .. tostring(c)
    end
  end
  order = nextOrder
  local appsSig = table.concat(sigParts, "\002")
  if appsSig ~= lastAppsSig then
    lastAppsSig = appsSig
    noctalia.state.set("deskclock.apps", list)
  end
  syncHyprUnread(keys)
end

local function clearApp(targetKey)
  if type(targetKey) ~= "string" or targetKey == "" then
    return
  end
  local removed = false
  for id, k in pairs(notifs) do
    if k == targetKey then
      notifs[id] = nil
      removed = true
    end
  end
  for i = #order, 1, -1 do
    if order[i] == targetKey then
      table.remove(order, i)
      removed = true
    end
  end
  if removed then
    publish()
  end
end

local function addNotification(id, msg)
  local key = string.lower(msg.desktopEntry ~= "" and msg.desktopEntry or msg.app)
  if key == "" then
    key = "unknown"
  end
  local needIcon = nil
  if appInfo[key] == nil then
    pruneAppInfo()
    appInfo[key] = {
      name = msg.app ~= "" and msg.app or key,
      desktopEntry = msg.desktopEntry ~= "" and msg.desktopEntry or nil,
    }
    appInfoCount += 1
    needIcon = { msg.desktopEntry, msg.appIcon, msg.app, msg.imagePath }
  elseif msg.desktopEntry ~= "" and appInfo[key].desktopEntry == nil then
    appInfo[key].desktopEntry = msg.desktopEntry
  end
  for i, k in ipairs(order) do
    if k == key then
      table.remove(order, i)
      break
    end
  end
  table.insert(order, key)
  notifs[id] = key
  if needIcon then
    resolveIcon(key, needIcon, 1, true)
  end
  publish()
end

local function onLine(line)
  if string.byte(line, 1) == 32 then
    if current == nil then
      return
    end
  else
    current = nil
    if string.sub(line, 1, 17) == "method call time=" then
      if string.find(line, "member=Notify", 1, true) then
        local sender = string.match(line, "sender=([^%s;]+)") or ""
        local serial = string.match(line, "serial=([^%s;]+)") or ""
        current = {
          type = "notify", key = sender .. "#" .. serial,
          strings = 0, app = "", appIcon = "", desktopEntry = "", imagePath = "", hintKey = nil,
        }
      end
    elseif string.sub(line, 1, 19) == "method return time=" then
      if next(pending) ~= nil then
        local dest = string.match(line, "destination=([^%s;]+)") or ""
        local replySerial = string.match(line, "reply_serial=([^%s;]+)") or ""
        local key = dest .. "#" .. replySerial
        if pending[key] then
          current = { type = "reply", msg = pending[key] }
          pending[key] = nil
        end
      end
    elseif string.sub(line, 1, 12) == "signal time=" and string.find(line, "member=NotificationClosed", 1, true) then
      current = { type = "closed", values = {} }
    end
    return
  end

  if current.type == "notify" then
    if string.sub(line, 1, 9) == "   int32 " then
      prunePending()
      current.ts = noctalia.nowMs()
      pending[current.key] = current
      current = nil
      return
    end
    if current.strings < 2 then
      local top = string.match(line, "^   string \"(.*)\"$")
      if top then
        current.strings += 1
        if current.strings == 1 then
          current.app = top
        else
          current.appIcon = top
        end
        return
      end
    end
    if current.hintKey then
      local value = string.match(line, "variant%s+string \"(.*)\"$")
      if value then
        if current.hintKey == "desktop-entry" then
          current.desktopEntry = value
        else
          current.imagePath = value
        end
        current.hintKey = nil
        return
      end
    end
    local hint = string.match(line, "^%s%s%s%s+string \"([%w%-]+)\"$")
    if hint == "desktop-entry" or hint == "image-path" then
      current.hintKey = hint
    end
  elseif current.type == "reply" then
    local id = string.match(line, "^%s+uint32 (%d+)$")
    if id then
      addNotification(id, current.msg)
      current = nil
    end
  elseif current.type == "closed" then
    local v = string.match(line, "^%s+uint32 (%d+)$")
    if v then
      table.insert(current.values, v)
      if #current.values == 2 then
        local id, reason = current.values[1], current.values[2]
        -- reason 1 = toast expired; it is still unread in Noctalia's history
        if reason ~= "1" and notifs[id] then
          notifs[id] = nil
          publish()
        end
        current = nil
      end
    end
  end
end

noctalia.state.watch("deskclock.cmd", function(value)
  if type(value) ~= "string" then
    return
  end
  if string.sub(value, 1, 6) == "clear:" then
    if next(notifs) ~= nil or #order > 0 then
      notifs = {}
      order = {}
      publish()
    end
  elseif string.sub(value, 1, 10) == "clear-app:" then
    local rest = string.sub(value, 11)
    local targetKey = string.match(rest, "^(.*):%d+$") or rest
    clearApp(targetKey)
  end
end)

-- noctalia msg plugin andiakbar/deskclock:notifs all dump|clear|clear-app:<key>
function onIpc(event, payload)
  if event == "dump" then
    noctalia.log("unread apps: " .. (noctalia.json.encode(noctalia.state.get("deskclock.apps") or {}) or "?"))
  elseif event == "clear" then
    if next(notifs) ~= nil or #order > 0 then
      notifs = {}
      order = {}
      publish()
    end
  elseif type(event) == "string" and string.sub(event, 1, 10) == "clear-app:" then
    clearApp(string.sub(event, 11))
  elseif event == "clear-app" and type(payload) == "string" then
    clearApp(payload)
  end
end

publish()
noctalia.runStream(
  "dbus-monitor --session \"type='method_call',interface='org.freedesktop.Notifications',member='Notify'\" \"type='signal',interface='org.freedesktop.Notifications',member='NotificationClosed'\" \"type='method_return',sender='org.freedesktop.Notifications'\"",
  onLine
)
