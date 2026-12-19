--!nonstrict
-- Desktop tile: date, time, optional Pomodoro pill, clickable unread-notification app capsules, and Now Playing pill.

local common = require("./lib/common.luau")

local apps = noctalia.state.get("deskclock.apps") or {}
local mediaText = noctalia.state.get("deskclock.media") or ""
local pomo = noctalia.state.get("deskclock.pomo")
if type(pomo) ~= "table" then
  pomo = {}
end
local hoveredKey = nil
local mediaHovered = false
local pomoHovered = false
local lastDate = nil
local lastTime = nil
local lastPomoSig = nil

local function pomoSig(p)
  if type(p) ~= "table" or p.active ~= true then
    return "0"
  end
  return "1|" .. (p.paused == true and "P" or "R") .. "|" .. tostring(math.max(0, math.floor(tonumber(p.remainingSec) or 0)))
end

local function findHoveredApp()
  if hoveredKey == nil then
    return nil
  end
  for _, app in ipairs(apps) do
    local k = app.key or app.name
    if k == hoveredKey then
      return app
    end
  end
  return nil
end

local function sanitizeArg(s)
  return string.gsub(tostring(s or ""), '["\\\r\n]', "")
end

local function render(force)
  local dateStr = noctalia.formatTime("{:%A, %d %B %Y}")
  local timeStr = noctalia.formatTime("{:%H:%M}")
  local sig = pomoSig(pomo)
  if not force and dateStr == lastDate and timeStr == lastTime and sig == lastPomoSig then
    return
  end
  lastDate = dateStr
  lastTime = timeStr
  lastPomoSig = sig

  local rows = {
    ui.label({
      text = dateStr,
      fontSize = 16,
      fontWeight = "medium",
      color = "on_surface/0.78",
    }),
    ui.label({
      text = timeStr,
      fontSize = 68,
      fontWeight = "bold",
      fontFamily = "JetBrainsMono Nerd Font Propo",
      color = "on_surface",
    }),
  }

  if type(pomo) == "table" and pomo.active == true then
    local paused = pomo.paused == true
    local fill = paused and (pomoHovered and "on_surface/0.16" or "on_surface/0.10")
      or (pomoHovered and "primary/0.26" or "primary/0.16")
    local fg = paused and "on_surface/0.55" or "on_surface/0.92"
    local iconColor = paused and "on_surface/0.55" or "primary"
    table.insert(rows, ui.row({
      fill = fill,
      radius = 12,
      paddingH = 10,
      height = 24,
      gap = 6,
      align = "center",
      justify = "center",
      onHover = "onPomoHover",
      onClick = "onPomoClicked",
    }, {
      ui.glyph({ name = paused and "player-pause" or "alarm", size = 13, color = iconColor }),
      ui.label({
        text = common.formatDuration(pomo.remainingSec),
        fontSize = 12,
        fontWeight = "semibold",
        fontFamily = "JetBrainsMono Nerd Font Propo",
        color = fg,
      }),
    }))
  end

  if #apps > 0 then
    local icons = {}
    for _, app in ipairs(apps) do
      local appKey = app.key or string.lower(app.name or "")
      local appName = app.name or appKey
      local isHovered = (hoveredKey == appKey)
      local iconWidget
      if app.icon then
        iconWidget = ui.image({ key = appKey, path = app.icon, width = 20, height = 20 })
      else
        iconWidget = ui.glyph({ key = appKey, name = "bell", size = 18, color = "on_surface/0.9" })
      end

      local itemChildren = { iconWidget }
      local count = app.count or 1
      if count > 1 then
        table.insert(itemChildren, ui.row({
          fill = isHovered and "primary" or "primary/0.85",
          radius = 8,
          paddingH = 5,
          height = 16,
          align = "center",
          justify = "center",
        }, {
          ui.label({
            text = tostring(count),
            fontSize = 11,
            fontWeight = "bold",
            color = "on_primary",
          }),
        }))
      end

      table.insert(icons, ui.row({
        key = appKey,
        fill = isHovered and "on_surface/0.20" or "on_surface/0.10",
        radius = 12,
        paddingH = 8,
        height = 30,
        gap = 5,
        align = "center",
        justify = "center",
        onHover = function(state)
          local nextKey = (state == "true") and appKey or nil
          if nextKey ~= hoveredKey then
            hoveredKey = nextKey
            render(true)
          end
        end,
        onClick = function()
          hoveredKey = nil
          noctalia.state.set("deskclock.cmd", "clear-app:" .. appKey .. ":" .. tostring(noctalia.nowMs()))
          local expr = string.format(
            'local m = package.loaded["config.deskclock"]; if m and m.focus_app then m.focus_app("%s", "%s") end',
            sanitizeArg(app.desktopEntry or appKey),
            sanitizeArg(appName)
          )
          noctalia.runAsync({ "hyprctl", "eval", expr })
        end,
      }, itemChildren))
    end

    table.insert(rows, ui.row({
      gap = 8,
      align = "center",
      justify = "center",
    }, icons))

    local hovered = findHoveredApp()
    if hovered then
      local count = hovered.count or 1
      local caption = count > 1 and (hovered.name .. " · " .. tostring(count)) or hovered.name
      table.insert(rows, ui.row({
        fill = "on_surface/0.12",
        radius = 10,
        paddingH = 8,
        height = 20,
        align = "center",
        justify = "center",
      }, {
        ui.label({
          text = caption,
          fontSize = 11,
          fontWeight = "medium",
          color = "on_surface/0.82",
        }),
      }))
    end
  end

  if type(mediaText) == "string" and mediaText ~= "" then
    table.insert(rows, ui.row({
      fill = mediaHovered and "on_surface/0.18" or "on_surface/0.10",
      radius = 12,
      paddingH = 10,
      height = 24,
      gap = 6,
      align = "center",
      justify = "center",
      onHover = "onMediaHover",
      onClick = "onMediaClicked",
    }, {
      ui.glyph({ name = mediaHovered and "player-play" or "music", size = 13, color = "primary" }),
      ui.label({
        text = mediaText,
        fontSize = 12,
        fontWeight = "medium",
        color = mediaHovered and "on_surface/0.95" or "on_surface/0.82",
        maxLines = 1,
        maxWidth = 380,
      }),
    }))
  end

  desktopWidget.render(ui.column({ gap = 8, align = "center", justify = "center" }, rows))
end

local function scheduleNextMinute()
  noctalia.setUpdateInterval(common.msToNextMinute())
end

function update()
  render(false)
  scheduleNextMinute()
end

function onMediaHover(state)
  local nextHovered = (state == "true")
  if nextHovered ~= mediaHovered then
    mediaHovered = nextHovered
    render(true)
  end
end

function onMediaClicked()
  noctalia.runAsync({ "noctalia", "msg", "media", "toggle" })
end

function onPomoHover(state)
  local nextHovered = (state == "true")
  if nextHovered ~= pomoHovered then
    pomoHovered = nextHovered
    render(true)
  end
end

function onPomoClicked()
  local cur = type(pomo) == "table" and pomo or {}
  if cur.active ~= true then
    return
  end
  local now = noctalia.nowMs()
  if cur.paused == true then
    local rem = math.max(1, math.floor(tonumber(cur.remainingSec) or 0))
    noctalia.state.set("deskclock.pomo", {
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
    noctalia.state.set("deskclock.pomo", {
      active = true,
      paused = true,
      remainingSec = rem,
      label = cur.label or "Focus",
      endAtMs = nil,
      updatedAtMs = now,
    })
  end
end

noctalia.state.watch("deskclock.apps", function(value)
  apps = value or {}
  if #apps == 0 or findHoveredApp() == nil then
    hoveredKey = nil
  end
  render(true)
end)

noctalia.state.watch("deskclock.media", function(value)
  mediaText = type(value) == "string" and value or ""
  if mediaText == "" then
    mediaHovered = false
  end
  render(true)
end)

noctalia.state.watch("deskclock.pomo", function(value)
  pomo = type(value) == "table" and value or {}
  if pomo.active ~= true then
    pomoHovered = false
  end
  render(false)
end)

scheduleNextMinute()
render(true)
