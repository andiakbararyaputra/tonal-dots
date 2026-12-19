--!nonstrict
-- Contextual zero-polling status pill for the top bar; hidden when all modes are default.
-- Also hosts the zero-daemon Pomodoro/Focus timer (polls at 1s ONLY while running).

local common = require("./lib/common.luau")

local IDLE_POLL_MS = 3600000
local POMO_POLL_MS = 1000
local DEFAULT_POMO_MINS = 25
local IPC_DEBOUNCE_MS = 250
local lastIntervalMs = nil

local function getState()
  local s = noctalia.state.get("deskclock.status")
  return type(s) == "table" and s or {}
end

local function getBadges()
  local b = noctalia.state.get("deskclock.badges")
  return type(b) == "table" and b or {}
end

local function getPomo()
  local p = noctalia.state.get("deskclock.pomo")
  return type(p) == "table" and p or {}
end

local function isPomoRunning(p)
  return p.active == true and p.paused ~= true
end

local function setIntervalOnce(ms)
  if lastIntervalMs ~= ms then
    lastIntervalMs = ms
    noctalia.setUpdateInterval(ms)
  end
end

local function syncPomoInterval()
  if isPomoRunning(getPomo()) then
    setIntervalOnce(POMO_POLL_MS)
  else
    setIntervalOnce(IDLE_POLL_MS)
  end
end

local function setPomo(nextPomo)
  noctalia.state.set("deskclock.pomo", nextPomo)
end

local function clearPomo()
  setPomo({
    active = false,
    paused = false,
    remainingSec = 0,
    label = "",
    endAtMs = nil,
    updatedAtMs = noctalia.nowMs(),
  })
end

local function notifyPomoDone()
  noctalia.runAsync({ "noctalia", "msg", "osd-show", "alarm", "Focus Timer Done" })
  noctalia.runAsync({ "notify-send", "-a", "Desk Clock", "-i", "alarm-symbolic", "Focus Timer Done", "Take a short break." })
end

local function parseDurationMins(raw)
  local mins = tonumber(raw)
  if not mins or mins <= 0 then
    return DEFAULT_POMO_MINS
  end
  return math.min(180, math.max(1, math.floor(mins)))
end

local function startPomo(minsRaw, fromIpc)
  local mins = parseDurationMins(minsRaw)
  local now = noctalia.nowMs()
  local totalSec = mins * 60
  local nextEndAt = now + totalSec * 1000
  if fromIpc then
    local cur = getPomo()
    local updated = tonumber(cur.updatedAtMs) or 0
    if isPomoRunning(cur)
      and (now - updated) < IPC_DEBOUNCE_MS
      and math.abs((tonumber(cur.endAtMs) or 0) - nextEndAt) < 2000
    then
      return
    end
  end
  setPomo({
    active = true,
    paused = false,
    remainingSec = totalSec,
    label = "Focus",
    endAtMs = nextEndAt,
    updatedAtMs = now,
  })
end

local function togglePomo(fromIpc)
  local cur = getPomo()
  local now = noctalia.nowMs()
  if fromIpc then
    local updated = tonumber(cur.updatedAtMs) or 0
    if (now - updated) < IPC_DEBOUNCE_MS then
      return
    end
  end
  if cur.active ~= true then
    startPomo(DEFAULT_POMO_MINS, false)
    return
  end
  if cur.paused == true then
    local rem = math.max(1, math.floor(tonumber(cur.remainingSec) or 0))
    setPomo({
      active = true,
      paused = false,
      remainingSec = rem,
      label = cur.label or "Focus",
      endAtMs = now + rem * 1000,
      updatedAtMs = now,
    })
  else
    local endAt = tonumber(cur.endAtMs)
    local rem = endAt and math.max(1, math.ceil((endAt - now) / 1000)) or math.max(0, math.floor(tonumber(cur.remainingSec) or 0))
    setPomo({
      active = true,
      paused = true,
      remainingSec = rem,
      label = cur.label or "Focus",
      endAtMs = nil,
      updatedAtMs = now,
    })
  end
end

local function resetPomo()
  local cur = getPomo()
  if cur.active == true or cur.paused == true or (tonumber(cur.remainingSec) or 0) > 0 then
    clearPomo()
  end
end

local function render()
  local s = getState()
  local b = getBadges()
  local p = getPomo()
  syncPomoInterval()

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
  if s.eco == true then
    table.insert(modeItems, ui.row({ gap = 3, align = "center" }, {
      ui.glyph({ name = "leaf", size = 14, color = "secondary" }),
      ui.label({
        text = s.lowhz == true and "Eco · 48Hz" or "Eco",
        fontSize = 11,
        fontWeight = "semibold",
        color = "secondary",
      }),
    }))
  elseif s.lowhz == true then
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

  if p.active == true then
    local paused = p.paused == true
    local color = paused and "on_surface/0.55" or "primary"
    local glyph = paused and "player-pause" or "alarm"
    table.insert(groups, ui.row({ gap = 4, align = "center", onClick = "onPomoClicked" }, {
      ui.glyph({ name = glyph, size = 14, color = color }),
      ui.label({
        text = common.formatDuration(p.remainingSec),
        fontSize = 11,
        fontWeight = "semibold",
        fontFamily = "JetBrainsMono Nerd Font Propo",
        color = color,
      }),
    }))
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
    eco = false,
    power = "balanced",
  }
  local any = false
  for entry in string.gmatch(raw, "[^,]+") do
    local k, v = string.match(entry, "^([^=]+)=([^=]+)$")
    if k == "gaming" or k == "dnd" or k == "caffeine" or k == "lowhz" or k == "eco" then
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
  return (a.gaming == true) == (b.gaming == true)
    and (a.dnd == true) == (b.dnd == true)
    and (a.caffeine == true) == (b.caffeine == true)
    and (a.lowhz == true) == (b.lowhz == true)
    and (a.eco == true) == (b.eco == true)
    and (a.power or "balanced") == (b.power or "balanced")
end

local function badgesEqual(a, b)
  return (tonumber(a.scratch) or 0) == (tonumber(b.scratch) or 0)
    and (a.pip == true) == (b.pip == true)
end

local function handlePomoIpc(cmd)
  if type(cmd) ~= "string" or cmd == "" then
    return
  end
  if cmd == "toggle" then
    togglePomo(true)
  elseif cmd == "reset" then
    resetPomo()
  elseif cmd == "start" then
    startPomo(DEFAULT_POMO_MINS, true)
  elseif string.sub(cmd, 1, 6) == "start:" then
    startPomo(string.sub(cmd, 7), true)
  end
end

function update()
  local p = getPomo()
  if not isPomoRunning(p) then
    setIntervalOnce(IDLE_POLL_MS)
    return
  end
  local now = noctalia.nowMs()
  local endAt = tonumber(p.endAtMs)
  if not endAt then
    local rem = math.max(0, math.floor(tonumber(p.remainingSec) or 0))
    endAt = now + rem * 1000
    setPomo({
      active = true,
      paused = false,
      remainingSec = rem,
      label = p.label or "Focus",
      endAtMs = endAt,
      updatedAtMs = now,
    })
    return
  end
  local remMs = endAt - now
  if remMs <= 0 then
    local lastDone = tonumber(noctalia.state.get("deskclock.pomoDoneEndAt")) or 0
    local shouldNotify = (lastDone ~= endAt)
    noctalia.state.set("deskclock.pomoDoneEndAt", endAt)
    clearPomo()
    if shouldNotify then
      notifyPomoDone()
    end
    return
  end
  local remSec = math.ceil(remMs / 1000)
  if remSec ~= (tonumber(p.remainingSec) or -1) then
    setPomo({
      active = true,
      paused = false,
      remainingSec = remSec,
      label = p.label or "Focus",
      endAtMs = endAt,
      updatedAtMs = now,
    })
  end
end

function onIpc(event, payload)
  local raw = nil
  if type(event) == "string" then
    if string.sub(event, 1, 5) == "pomo:" or (event == "pomo" and type(payload) == "string") then
      local pomoCmd = (event == "pomo") and payload or string.sub(event, 6)
      handlePomoIpc(pomoCmd)
      return
    elseif string.sub(event, 1, 7) == "badges:" or (event == "badges" and type(payload) == "string") then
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
        .. " badges: " .. (noctalia.json.encode(getBadges()) or "?")
        .. " pomo: " .. (noctalia.json.encode(getPomo()) or "?"))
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

function onPomoClicked()
  togglePomo(false)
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

noctalia.state.watch("deskclock.pomo", function()
  render()
end)

render()
noctalia.runAsync({ "sh", "-c", "\"$HOME/.config/noctalia/hooks/sync-status.sh\" --force" })
noctalia.runAsync({
  "hyprctl",
  "eval",
  'local m = package.loaded["config.deskclock"]; if m and m.sync_badges then m.sync_badges(true) end',
})
