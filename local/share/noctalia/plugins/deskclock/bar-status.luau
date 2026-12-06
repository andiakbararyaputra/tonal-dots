--!nonstrict
-- Contextual zero-polling status pill for the top bar; hidden when all modes are default.

local function getState()
  local s = noctalia.state.get("deskclock.status")
  return type(s) == "table" and s or {}
end

local function render()
  local s = getState()
  local items = {}

  if s.gaming == true then
    table.insert(items, ui.glyph({ name = "device-gamepad-2", size = 15, color = "primary" }))
  end
  if s.dnd == true then
    table.insert(items, ui.glyph({ name = "bell-off", size = 15, color = "error" }))
  end
  if s.caffeine == true then
    table.insert(items, ui.glyph({ name = "coffee", size = 15, color = "tertiary" }))
  end
  if s.lowhz == true then
    table.insert(items, ui.row({ gap = 3, align = "center" }, {
      ui.glyph({ name = "leaf", size = 14, color = "secondary" }),
      ui.label({ text = "48Hz", fontSize = 11, fontWeight = "semibold", color = "secondary" }),
    }))
  end
  if s.power == "performance" then
    table.insert(items, ui.glyph({ name = "flame", size = 15, color = "error" }))
  elseif s.power == "power-saver" then
    table.insert(items, ui.glyph({ name = "battery-eco", size = 15, color = "secondary" }))
  end

  if #items == 0 then
    barWidget.setVisible(false)
    return
  end

  barWidget.setVisible(true)
  barWidget.render(ui.row({ gap = 8, align = "center" }, items))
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

local function statesEqual(a, b)
  return a.gaming == b.gaming
    and a.dnd == b.dnd
    and a.caffeine == b.caffeine
    and a.lowhz == b.lowhz
    and a.power == b.power
end

function onIpc(event, payload)
  local raw = nil
  if type(event) == "string" then
    if string.sub(event, 1, 4) == "set:" then
      raw = string.sub(event, 5)
    elseif event == "set" and type(payload) == "string" then
      raw = payload
    elseif event == "dump" then
      noctalia.log("deskclock.status: " .. (noctalia.json.encode(getState()) or "?"))
      return
    end
  end
  local nextState = parsePayload(raw)
  if nextState and not statesEqual(getState(), nextState) then
    noctalia.state.set("deskclock.status", nextState)
  end
end

function onClick()
  noctalia.runAsync({ "sh", "-c", "\"$HOME/.config/hypr/scripts/quick-hub.sh\"" })
end

noctalia.state.watch("deskclock.status", function()
  render()
end)

render()
noctalia.runAsync({ "sh", "-c", "\"$HOME/.config/noctalia/hooks/sync-status.sh\" --force" })
