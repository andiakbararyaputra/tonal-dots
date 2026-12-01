--!nonstrict
-- Receives per-output overlap state pushed natively by Hyprland Lua (config/deskclock.lua)
-- and updates deskclock.covered so each monitor's bar swaps independently with zero polling/socat.

local covered = {} -- output name -> bool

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
    if string.sub(event, 1, 4) == "set:" then
      raw = string.sub(event, 5)
    elseif event == "set" and type(payload) == "string" then
      raw = payload
    elseif event == "dump" then
      noctalia.log("deskclock.covered: " .. (noctalia.json.encode(covered) or "?"))
      return
    end
  end
  local nextCovered = parsePayload(raw)
  if nextCovered then
    apply(nextCovered)
  end
end

-- Request initial state from Hyprland on Noctalia / plugin startup
noctalia.runAsync({
  "hyprctl",
  "eval",
  'local m = package.loaded["config.deskclock"]; if m and m.sync then m.sync(true) end',
})
