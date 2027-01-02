--!nonstrict
-- Receives per-output overlap state pushed natively by Hyprland Lua (config/deskclock.lua)
-- and updates deskclock.covered so each monitor's bar swaps independently with zero polling/socat.

local covered = {} -- output name -> bool
local locked = false
local mediaText = ""
local mediaInfoSig = ""
local lastMediaInfoRaw = nil
local lastCoveredRaw = nil

local function decodeMediaInfo(raw)
  if type(raw) ~= "string" then
    return nil, "", ""
  end
  local trimmed = noctalia.string.trim(raw)
  if trimmed == "" then
    return nil, "", ""
  end
  local ok, decoded = pcall(noctalia.json.decode, trimmed)
  if not ok or type(decoded) ~= "table" then
    return nil, "", ""
  end
  local title = type(decoded.title) == "string" and noctalia.string.trim(decoded.title) or ""
  if title == "" then
    return nil, "", ""
  end
  local artist = type(decoded.artist) == "string" and noctalia.string.trim(decoded.artist) or ""
  local art = type(decoded.art) == "string" and noctalia.string.trim(decoded.art) or ""
  local text = type(decoded.text) == "string" and noctalia.string.trim(decoded.text) or ""
  if text == "" then
    text = artist ~= "" and (title .. " · " .. artist) or title
  end
  local app = type(decoded.app) == "string" and noctalia.string.trim(decoded.app) or ""
  local player = type(decoded.player) == "string" and noctalia.string.trim(decoded.player) or ""
  local lengthUs = tonumber(decoded.lengthUs) or 0
  local positionUs = tonumber(decoded.positionUs) or 0
  local lengthMs = lengthUs > 0 and math.floor(lengthUs / 1000) or 0
  local positionMs = positionUs > 0 and math.floor(positionUs / 1000) or 0
  local now = noctalia.nowMs()
  local rawTs = tonumber(decoded.tsMs)
  local tsMs
  if rawTs and rawTs > 0 and (type(now) ~= "number" or now >= 1000000000000 or rawTs < 1000000000000) then
    tsMs = math.floor(rawTs)
  else
    tsMs = now
  end
  local sig = title
    .. "\0" .. artist
    .. "\0" .. art
    .. "\0" .. app
    .. "\0" .. player
    .. "\0" .. tostring(lengthMs)
    .. "\0" .. tostring(positionMs)
    .. "\0" .. tostring(tsMs)
  return {
    title = title,
    artist = artist,
    art = art,
    app = app,
    player = player,
    lengthMs = lengthMs,
    positionMs = positionMs,
    tsMs = tsMs,
  }, sig, text
end

local function applyMediaInfo(raw)
  if raw == lastMediaInfoRaw then
    return
  end
  lastMediaInfoRaw = raw
  local nextInfo, nextSig, nextText = decodeMediaInfo(raw)
  if nextSig ~= mediaInfoSig then
    mediaInfoSig = nextSig
    noctalia.state.set("deskclock.mediaInfo", nextInfo)
  end
  if nextText ~= mediaText then
    mediaText = nextText
    noctalia.state.set("deskclock.media", nextText)
  end
end

local function apply(nextCovered)
  local changed = false
  for k, v in pairs(nextCovered) do
    if covered[k] ~= v then
      changed = true
      break
    end
  end
  if not changed then
    for k, _ in pairs(covered) do
      if nextCovered[k] == nil then
        changed = true
        break
      end
    end
  end
  if not changed then
    return
  end
  covered = nextCovered
  noctalia.state.set("deskclock.covered", nextCovered)
end

local function parsePayload(raw)
  if type(raw) ~= "string" or raw == "" then
    return nil
  end
  local nextCovered = {}
  local any = false
  for entry in string.gmatch(raw, "[^,]+") do
    local name, val = string.match(entry, "^([^=]+)=([01])$")
    if name and val then
      nextCovered[name] = (val == "1")
      any = true
    end
  end
  return any and nextCovered or nil
end

function onIpc(event, payload)
  local raw = nil
  if type(event) == "string" then
    if event == "lock:1" or (event == "lock" and payload == "1") then
      if not locked then
        locked = true
        noctalia.state.set("deskclock.locked", true)
      end
      return
    elseif event == "lock:0" or (event == "lock" and payload == "0") then
      if locked then
        locked = false
        noctalia.state.set("deskclock.locked", false)
      end
      return
    elseif string.sub(event, 1, 11) == "media_info:" or (event == "media_info" and type(payload) == "string") then
      local rawInfo = (event == "media_info") and payload or string.sub(event, 12)
      applyMediaInfo(rawInfo)
      return
    elseif string.sub(event, 1, 6) == "media:" or (event == "media" and type(payload) == "string") then
      local nextMedia = (event == "media") and payload or string.sub(event, 7)
      if nextMedia ~= mediaText then
        mediaText = nextMedia
        noctalia.state.set("deskclock.media", nextMedia)
      end
      return
    elseif string.sub(event, 1, 4) == "set:" then
      raw = string.sub(event, 5)
    elseif event == "set" and type(payload) == "string" then
      raw = payload
    elseif event == "dump" then
      noctalia.log("deskclock.covered: " .. (noctalia.json.encode(covered) or "?")
        .. " locked=" .. tostring(locked)
        .. " media=" .. mediaText
        .. " mediaInfo=" .. (mediaInfoSig ~= "" and "set" or "empty"))
      return
    end
  end
  if raw == nil or raw == lastCoveredRaw then
    return
  end
  local nextCovered = parsePayload(raw)
  if nextCovered then
    lastCoveredRaw = raw
    apply(nextCovered)
  end
end

if noctalia.state.get("deskclock.locked") ~= false then
  noctalia.state.set("deskclock.locked", false)
end
if noctalia.state.get("deskclock.media") ~= "" then
  noctalia.state.set("deskclock.media", "")
end
if noctalia.state.get("deskclock.mediaInfo") ~= nil then
  noctalia.state.set("deskclock.mediaInfo", nil)
end

noctalia.runAsync({
  "sh",
  "-c",
  'd="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"; [ -r "$d/hypr-pip-playing.media" ] && cat "$d/hypr-pip-playing.media"; printf "\\036"; [ -r "$d/hypr-pip-playing.media_info" ] && cat "$d/hypr-pip-playing.media_info"; true',
}, function(res)
  local stdout = res and res.stdout or ""
  local sep = string.find(stdout, "\030", 1, true)
  local rawMedia = sep and string.sub(stdout, 1, sep - 1) or stdout
  local rawInfo = sep and string.sub(stdout, sep + 1) or ""
  local initialMedia = noctalia.string.trim(rawMedia)
  if initialMedia ~= "" and initialMedia ~= mediaText then
    mediaText = initialMedia
    noctalia.state.set("deskclock.media", initialMedia)
  end
  local initialInfo = noctalia.string.trim(rawInfo)
  if initialInfo ~= "" and mediaInfoSig == "" then
    applyMediaInfo(initialInfo)
  end
end)

-- Request initial state from Hyprland on Noctalia / plugin startup
noctalia.runAsync({
  "hyprctl",
  "eval",
  'local m = package.loaded["config.deskclock"]; if m and m.sync then m.sync(true) end',
})
