--!nonstrict
-- Contextual zero-polling status pill for the top bar; hidden when all modes are default.

local function getState()
  local s = noctalia.state.get("deskclock.status")
  return type(s) == "table" and s or {}
end

local function getBadges()
  local b = noctalia.state.get("deskclock.badges")
  return type(b) == "table" and b or {}
end

local function render()
  local s = getState()
  local b = getBadges()
  local modeItems = {}

  if s.gaming == true then
    table.insert(modeItems, ui.glyph({ name = "device-gamepad-2", size = 15, color = "primary" }))
  end
  if s.dnd == true then
    table.insert(modeItems, ui.glyph({ name = "bell-off", size = 15, color = "error" }))
  end
  if s.caffeine == true then
    table.insert(modeItems, ui.glyph({ name = "coffee", size = 15, color = "tertiary" }))
  end
  if s.lowhz == true then
    table.insert(modeItems, ui.row({ gap = 3, align = "center" }, {
      ui.glyph({ name = "leaf", size = 14, color = "secondary" }),
      ui.label({ text = "48Hz", fontSize = 11, fontWeight = "semibold", color = "secondary" }),
    }))
  end
  if s.power == "performance" then
    table.insert(modeItems, ui.glyph({ name = "flame", size = 15, color = "error" }))
  elseif s.power == "power-saver" then
    table.insert(modeItems, ui.glyph({ name = "battery-eco", size = 15, color = "secondary" }))
  end

  local groups = {}
  if #modeItems > 0 then
    table.insert(groups, ui.row({ gap = 8, align = "center", onClick = "onQuickHubClicked" }, modeItems))
  end

  if b.pip == true then
    table.insert(groups, ui.row({ gap = 4, align = "center", onClick = "onPipClicked" }, {
      ui.glyph({ name = "picture-in-picture", size = 15, color = "primary" }),
    }))
  end

  local scratch = tonumber(b.scratch) or 0
  if scratch > 0 then
    local scratchChildren = {
      ui.glyph({ name = "stack-2", size = 15, color = "secondary" }),
    }
    if scratch > 1 then
      table.insert(scratchChildren, ui.label({
        text = tostring(scratch),
        fontSize = 11,
        fontWeight = "semibold",
        color = "secondary",
      }))
    end
    table.insert(groups, ui.row({ gap = 3, align = "center", onClick = "onScratchpadClicked" }, scratchChildren))
  end

  if #groups == 0 then
    barWidget.setVisible(false)
    return
  end

  barWidget.setVisible(true)
  barWidget.render(ui.row({ gap = 10, align = "center" }, groups))
end

local function parsePayload(raw)
  if type(raw) ~= "string" or raw == "" then
    return nil
  end
  local nextState = {
    gaming = false,
    dnd = false,
    caffeine = false,
    lowhz = false,
    power = "balanced",
  }
  local any = false
  for entry in string.gmatch(raw, "[^,]+") do
    local k, v = string.match(entry, "^([^=]+)=([^=]+)$")
    if k == "gaming" or k == "dnd" or k == "caffeine" or k == "lowhz" then
      nextState[k] = (v == "1" or v == "true" or v == "on")
      any = true
    elseif k == "power" then
      nextState.power = v
      any = true
    end
  end
  return any and nextState or nil
end

local function parseBadges(raw)
  if type(raw) ~= "string" or raw == "" then
    return nil
  end
  local nextBadges = {
    scratch = 0,
    pip = false,
  }
  local any = false
  for entry in string.gmatch(raw, "[^,]+") do
    local k, v = string.match(entry, "^([^=]+)=([^=]+)$")
    if k == "scratch" then
      nextBadges.scratch = math.max(0, math.floor(tonumber(v) or 0))
      any = true
    elseif k == "pip" then
      nextBadges.pip = (v == "1" or v == "true" or v == "on")
      any = true
    end
  end
  return any and nextBadges or nil
end

local function statesEqual(a, b)
  return a.gaming == b.gaming
    and a.dnd == b.dnd
    and a.caffeine == b.caffeine
    and a.lowhz == b.lowhz
    and a.power == b.power
end

local function badgesEqual(a, b)
  return (tonumber(a.scratch) or 0) == (tonumber(b.scratch) or 0)
    and (a.pip == true) == (b.pip == true)
end

function onIpc(event, payload)
  local raw = nil
  if type(event) == "string" then
    if string.sub(event, 1, 7) == "badges:" or (event == "badges" and type(payload) == "string") then
      local badgeRaw = (event == "badges") and payload or string.sub(event, 8)
      local nextBadges = parseBadges(badgeRaw)
      if nextBadges and not badgesEqual(getBadges(), nextBadges) then
        noctalia.state.set("deskclock.badges", nextBadges)
      end
      return
    elseif string.sub(event, 1, 4) == "set:" then
      raw = string.sub(event, 5)
    elseif event == "set" and type(payload) == "string" then
      raw = payload
    elseif event == "dump" then
      noctalia.log("deskclock.status: " .. (noctalia.json.encode(getState()) or "?")
        .. " badges: " .. (noctalia.json.encode(getBadges()) or "?"))
      return
    end
  end
  local nextState = parsePayload(raw)
  if nextState and not statesEqual(getState(), nextState) then
    noctalia.state.set("deskclock.status", nextState)
  end
end

function onQuickHubClicked()
  noctalia.runAsync({ "sh", "-c", "\"$HOME/.config/hypr/scripts/quick-hub.sh\"" })
end

function onPipClicked()
  noctalia.runAsync({ "hyprctl", "eval", 'local m = package.loaded["config.autopip"]; if m and m.restore then m.restore() end' })
end

function onScratchpadClicked()
  noctalia.runAsync({ "hyprctl", "dispatch", "togglespecialworkspace" })
end

noctalia.state.watch("deskclock.status", function()
  render()
end)

noctalia.state.watch("deskclock.badges", function()
  render()
end)

render()
noctalia.runAsync({ "sh", "-c", "\"$HOME/.config/noctalia/hooks/sync-status.sh\" --force" })
noctalia.runAsync({
  "hyprctl",
  "eval",
  'local m = package.loaded["config.deskclock"]; if m and m.sync_badges then m.sync_badges(true) end',
})
