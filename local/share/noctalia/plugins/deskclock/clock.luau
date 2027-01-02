--!nonstrict
-- Desktop tile: date, time, optional Pomodoro pill, and clickable unread-notification app capsules.

local common = require("./lib/common.luau")

local DORMANT_POLL_MS = 3600000
local EMPTY = {}
local setIntervalOnce = common.makeIntervalSetter()
local apps = noctalia.state.get("deskclock.apps")
if type(apps) ~= "table" then
  apps = EMPTY
end
local pomo = noctalia.state.get("deskclock.pomo")
if type(pomo) ~= "table" then
  pomo = EMPTY
end
local lastLocked = common.locked()
local hoveredKey = nil
local pomoHovered = false
local lastRenderSig = nil
local appHandlers = {} -- appKey -> { target, name, onHover, onClick }

local function buildAppsSig(list)
  local count = #list
  if count == 0 then
    return ""
  end
  local parts = {}
  for i = 1, count do
    local app = list[i]
    local appKey = app.key or string.lower(app.name or "")
    local appName = app.name or appKey
    parts[i] = appKey
      .. "\001" .. appName
      .. "\001" .. (app.desktopEntry or "")
      .. "\001" .. (app.icon or "")
      .. "\001" .. tostring(app.count or 1)
  end
  return table.concat(parts, "\002")
end

local appsSig = buildAppsSig(apps)
local render

local function pomoSig(p)
  if type(p) ~= "table" or p.active ~= true then
    return "0"
  end
  local phase = (p.phase == "short_break" or p.phase == "long_break") and p.phase or "focus"
  local round = math.max(1, math.min(4, math.floor(tonumber(p.round) or 1)))
  local stateTag = (p.awaitingConfirm == true and "A") or (p.paused == true and "P") or "R"
  return "1|"
    .. stateTag
    .. "|" .. phase
    .. "|" .. tostring(round)
    .. "|" .. tostring(math.max(0, math.floor(tonumber(p.remainingSec) or 0)))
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

local function syncAppHandlers(list)
  local nextHandlers = {}
  for _, app in ipairs(list) do
    local appKey = app.key or string.lower(app.name or "")
    local appName = app.name or appKey
    local target = app.desktopEntry or appKey
    local prev = appHandlers[appKey]
    if prev and prev.target == target and prev.name == appName then
      nextHandlers[appKey] = prev
    else
      local focusExpr = string.format(
        'local m = package.loaded["config.deskclock"]; if m and m.focus_app then m.focus_app("%s", "%s") end',
        sanitizeArg(target),
        sanitizeArg(appName)
      )
      nextHandlers[appKey] = {
        target = target,
        name = appName,
        onHover = function(state)
          local nextKey = (state == "true") and appKey or nil
          if nextKey ~= hoveredKey then
            hoveredKey = nextKey
            render(false)
          end
        end,
        onClick = function()
          hoveredKey = nil
          noctalia.state.set("deskclock.cmd", "clear-app:" .. appKey .. ":" .. tostring(noctalia.nowMs()))
          noctalia.runAsync({ "hyprctl", "eval", focusExpr })
        end,
      }
    end
  end
  appHandlers = nextHandlers
end

syncAppHandlers(apps)

render = function(force)
  if lastLocked then
    setIntervalOnce(DORMANT_POLL_MS)
    return
  end
  local dateStr = noctalia.formatTime("{:%A  ·  %d %B}")
  local timeStr = noctalia.formatTime("{:%H:%M}")
  local sig = pomoSig(pomo)
  local renderSig = dateStr
    .. "\003" .. timeStr
    .. "\003" .. sig
    .. "\003" .. ((pomo.active == true and pomoHovered) and "1" or "0")
    .. "\003" .. appsSig
    .. "\003" .. ((#apps > 0 and hoveredKey) or "")
  if not force and renderSig == lastRenderSig then
    return
  end
  lastRenderSig = renderSig

  local hourStr, minStr = string.match(timeStr, "^(%d+):(%d+)$")
  local timeWidget
  if hourStr and minStr then
    timeWidget = ui.row({ gap = 4, align = "center", justify = "center" }, {
      ui.label({
        text = hourStr,
        fontSize = 68,
        fontWeight = "bold",
        fontFamily = "Adwaita Sans",
        color = "on_surface",
      }),
      ui.column({ gap = 11, paddingH = 6, align = "center", justify = "center" }, {
        ui.row({ width = 7, height = 7, radius = 999, fill = "primary" }, {}),
        ui.row({ width = 7, height = 7, radius = 999, fill = "primary" }, {}),
      }),
      ui.label({
        text = minStr,
        fontSize = 68,
        fontWeight = "bold",
        fontFamily = "Adwaita Sans",
        color = "on_surface",
      }),
    })
  else
    timeWidget = ui.label({
      text = timeStr,
      fontSize = 68,
      fontWeight = "bold",
      fontFamily = "Adwaita Sans",
      color = "on_surface",
    })
  end

  local rows = {
    ui.row({
      fill = "primary/0.16",
      radius = 999,
      paddingH = 14,
      paddingV = 4,
      align = "center",
      justify = "center",
    }, {
      ui.label({
        text = dateStr,
        fontSize = 12,
        fontWeight = "semibold",
        fontFamily = "Adwaita Sans",
        color = "primary",
      }),
    }),
    timeWidget,
  }

  if type(pomo) == "table" and pomo.active == true then
    local awaiting = pomo.awaitingConfirm == true
    local paused = pomo.paused == true
    local phase = (pomo.phase == "short_break" or pomo.phase == "long_break") and pomo.phase or "focus"
    local round = math.max(1, math.min(4, math.floor(tonumber(pomo.round) or 1)))
    local timeText = common.formatDuration(pomo.remainingSec)
    local fill
    local fg
    local iconColor
    local glyph
    local text
    local fontFamily = "JetBrainsMono Nerd Font Propo"

    if awaiting then
      fill = pomoHovered and "tertiary/0.30" or "tertiary/0.20"
      fg = "on_surface/0.95"
      iconColor = "tertiary"
      glyph = "player-play"
      text = "Start Focus " .. tostring(round) .. "/4"
      fontFamily = "Adwaita Sans"
    elseif paused then
      fill = pomoHovered and "surface_container_highest/0.82" or "surface_container_highest/0.64"
      fg = "on_surface/0.68"
      iconColor = "on_surface/0.68"
      glyph = "player-pause"
      if phase == "short_break" then
        text = "Break · " .. timeText
      elseif phase == "long_break" then
        text = "Long Break · " .. timeText
      else
        text = tostring(round) .. "/4 · " .. timeText
      end
    elseif phase == "short_break" then
      fill = pomoHovered and "surface_container_highest/0.86" or "surface_container_highest/0.72"
      fg = "on_surface/0.95"
      iconColor = "secondary"
      glyph = "coffee"
      text = "Break · " .. timeText
    elseif phase == "long_break" then
      fill = pomoHovered and "surface_container_highest/0.86" or "surface_container_highest/0.72"
      fg = "on_surface/0.95"
      iconColor = "tertiary"
      glyph = "mug"
      text = "Long Break · " .. timeText
    else
      fill = pomoHovered and "surface_container_highest/0.86" or "surface_container_highest/0.72"
      fg = "on_surface/0.95"
      iconColor = "primary"
      glyph = "clock"
      text = tostring(round) .. "/4 · " .. timeText
    end

    table.insert(rows, ui.row({
      fill = fill,
      radius = 999,
      paddingH = 12,
      paddingV = 5,
      gap = 6,
      align = "center",
      justify = "center",
      onHover = "onPomoHover",
      onClick = "onPomoClicked",
    }, {
      ui.glyph({ name = glyph, size = 13, color = iconColor }),
      ui.label({
        text = text,
        fontSize = 12,
        fontWeight = "semibold",
        fontFamily = fontFamily,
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
          radius = 999,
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

      local handler = appHandlers[appKey]
      table.insert(icons, ui.row({
        key = appKey,
        fill = isHovered and "surface_container_highest/0.86" or "surface_container_highest/0.72",
        radius = 999,
        paddingH = 10,
        paddingV = 5,
        gap = 5,
        align = "center",
        justify = "center",
        onHover = handler and handler.onHover or nil,
        onClick = handler and handler.onClick or nil,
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
        fill = "surface_container_highest/0.78",
        radius = 999,
        paddingH = 10,
        paddingV = 3,
        align = "center",
        justify = "center",
      }, {
        ui.label({
          text = caption,
          fontSize = 11,
          fontWeight = "medium",
          color = "on_surface/0.90",
        }),
      }))
    end
  end

  desktopWidget.render(ui.column({
    fill = "surface_container/0.58",
    border = "outline_variant/0.48",
    borderWidth = 1,
    radius = 28,
    paddingH = 28,
    paddingV = 16,
    gap = 7,
    align = "center",
    justify = "center",
  }, rows))
end

local function scheduleNextMinute()
  setIntervalOnce(lastLocked and DORMANT_POLL_MS or common.msToNextMinute())
end

function update()
  if lastLocked then
    setIntervalOnce(DORMANT_POLL_MS)
    return
  end
  render(false)
  scheduleNextMinute()
end

function onPomoHover(state)
  local nextHovered = (state == "true")
  if nextHovered ~= pomoHovered then
    pomoHovered = nextHovered
    render(false)
  end
end

function onPomoClicked()
  noctalia.runAsync({ "noctalia", "msg", "plugin", "andiakbar/deskclock:status", "all", "pomo:toggle" })
end

noctalia.state.watch("deskclock.apps", function(value)
  apps = type(value) == "table" and value or EMPTY
  appsSig = buildAppsSig(apps)
  syncAppHandlers(apps)
  if #apps == 0 or findHoveredApp() == nil then
    hoveredKey = nil
  end
  if not lastLocked then
    render(false)
  end
end)

noctalia.state.watch("deskclock.pomo", function(value)
  pomo = type(value) == "table" and value or EMPTY
  if pomo.active ~= true then
    pomoHovered = false
  end
  if not lastLocked then
    render(false)
  end
end)

noctalia.state.watch("deskclock.locked", function(value)
  local locked = value == true
  if locked ~= lastLocked then
    lastLocked = locked
    if locked then
      setIntervalOnce(DORMANT_POLL_MS)
    else
      scheduleNextMinute()
      render(false)
    end
  end
end)

scheduleNextMinute()
render(true)
