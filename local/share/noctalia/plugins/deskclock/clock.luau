--!nonstrict
-- Desktop tile: date, time, optional Pomodoro pill, clickable unread-notification app capsules, and Now Playing pill.

local common = require("./lib/common.luau")

local apps = noctalia.state.get("deskclock.apps") or {}
local mediaText = noctalia.state.get("deskclock.media") or ""
local mediaInfo = noctalia.state.get("deskclock.mediaInfo")
if type(mediaInfo) ~= "table" then
  mediaInfo = nil
end
local pomo = noctalia.state.get("deskclock.pomo")
if type(pomo) ~= "table" then
  pomo = {}
end
local hoveredKey = nil
local hoveredCtrl = nil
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
  local dateStr = noctalia.formatTime("{:%A  ·  %d %B}")
  local timeStr = noctalia.formatTime("{:%H:%M}")
  local sig = pomoSig(pomo)
  if not force and dateStr == lastDate and timeStr == lastTime and sig == lastPomoSig then
    return
  end
  lastDate = dateStr
  lastTime = timeStr
  lastPomoSig = sig

  local hourStr, minStr = string.match(timeStr, "^(%d+):(%d+)$")
  local timeWidget
  if hourStr and minStr then
    timeWidget = ui.row({ gap = 4, align = "center", justify = "center" }, {
      ui.label({
        text = hourStr,
        fontSize = 72,
        fontWeight = "bold",
        fontFamily = "Adwaita Sans",
        color = "on_surface",
      }),
      ui.column({ gap = 12, paddingH = 5, align = "center", justify = "center" }, {
        ui.row({ width = 9, height = 9, radius = 999, fill = "primary" }, {}),
        ui.row({ width = 9, height = 9, radius = 999, fill = "primary" }, {}),
      }),
      ui.label({
        text = minStr,
        fontSize = 72,
        fontWeight = "bold",
        fontFamily = "Adwaita Sans",
        color = "on_surface",
      }),
    })
  else
    timeWidget = ui.label({
      text = timeStr,
      fontSize = 72,
      fontWeight = "bold",
      fontFamily = "Adwaita Sans",
      color = "on_surface",
    })
  end

  local rows = {
    ui.row({
      fill = "surface_container/0.54",
      radius = 999,
      paddingH = 14,
      paddingV = 4,
      align = "center",
      justify = "center",
    }, {
      ui.label({
        text = dateStr,
        fontSize = 13,
        fontWeight = "semibold",
        fontFamily = "Adwaita Sans",
        color = "on_surface/0.92",
      }),
    }),
    timeWidget,
  }

  if type(pomo) == "table" and pomo.active == true then
    local paused = pomo.paused == true
    local fill = paused and (pomoHovered and "surface_container/0.72" or "surface_container/0.52")
      or (pomoHovered and "surface_container/0.76" or "surface_container/0.62")
    local fg = paused and "on_surface/0.68" or "on_surface/0.95"
    local iconColor = paused and "on_surface/0.68" or "primary"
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
      ui.glyph({ name = paused and "player-pause" or "clock", size = 13, color = iconColor }),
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

      table.insert(icons, ui.row({
        key = appKey,
        fill = isHovered and "surface_container/0.72" or "surface_container/0.56",
        radius = 999,
        paddingH = 10,
        paddingV = 5,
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
        fill = "surface_container/0.60",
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

  local activeMedia = nil
  if type(mediaInfo) == "table" and type(mediaInfo.title) == "string" and mediaInfo.title ~= "" then
    activeMedia = {
      title = mediaInfo.title,
      artist = type(mediaInfo.artist) == "string" and mediaInfo.artist or "",
      art = type(mediaInfo.art) == "string" and mediaInfo.art or "",
    }
  elseif type(mediaText) == "string" and mediaText ~= "" then
    activeMedia = {
      title = mediaText,
      artist = "",
      art = "",
    }
  end

  if activeMedia then
    local thumb
    if activeMedia.art ~= "" then
      thumb = ui.row({
        width = 34,
        height = 34,
        radius = 10,
        clip = true,
        fill = "surface_container/0.55",
        align = "center",
        justify = "center",
      }, {
        ui.image({
          key = activeMedia.art .. "|" .. activeMedia.title .. "|" .. activeMedia.artist,
          path = activeMedia.art,
          width = 34,
          height = 34,
        }),
      })
    else
      thumb = ui.row({
        width = 34,
        height = 34,
        radius = 10,
        fill = "primary/0.16",
        align = "center",
        justify = "center",
      }, {
        ui.glyph({ name = "music", size = 16, color = "primary" }),
      })
    end

    local textChildren = {
      ui.label({
        text = activeMedia.title,
        fontSize = 12,
        fontWeight = "semibold",
        color = "on_surface/0.95",
        maxLines = 1,
        maxWidth = 190,
      }),
    }
    if activeMedia.artist ~= "" then
      table.insert(textChildren, ui.label({
        text = activeMedia.artist,
        fontSize = 11,
        color = "on_surface/0.72",
        maxLines = 1,
        maxWidth = 190,
      }))
    end

    local function ctrlPill(id, glyph, action, isPrimary)
      local isHovered = (hoveredCtrl == id)
      local fill
      local fg
      if isPrimary then
        fill = isHovered and "primary" or "primary/0.85"
        fg = "on_primary"
      else
        fill = isHovered and "surface_container/0.88" or "surface_container/0.40"
        fg = isHovered and "on_surface" or "on_surface/0.82"
      end
      return ui.row({
        key = "media-" .. id,
        width = 26,
        height = 26,
        radius = 999,
        fill = fill,
        align = "center",
        justify = "center",
        onHover = function(state)
          local nextCtrl = (state == "true") and id or nil
          if nextCtrl ~= hoveredCtrl then
            hoveredCtrl = nextCtrl
            render(true)
          end
        end,
        onClick = function()
          noctalia.runAsync({ "noctalia", "msg", "media", action })
        end,
      }, {
        ui.glyph({ name = glyph, size = 13, color = fg }),
      })
    end

    table.insert(rows, ui.row({
      fill = "surface_container/0.58",
      radius = 18,
      paddingH = 10,
      paddingV = 7,
      gap = 10,
      align = "center",
      justify = "center",
    }, {
      thumb,
      ui.column({ gap = 1, align = "start", justify = "center" }, textChildren),
      ui.row({ gap = 4, align = "center", justify = "center" }, {
        ctrlPill("prev", "player-track-prev", "previous", false),
        ctrlPill("toggle", "player-pause", "toggle", true),
        ctrlPill("next", "player-track-next", "next", false),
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

noctalia.state.watch("deskclock.mediaInfo", function(value)
  mediaInfo = (type(value) == "table" and type(value.title) == "string" and value.title ~= "") and value or nil
  if not mediaInfo and mediaText == "" then
    hoveredCtrl = nil
  end
  render(true)
end)

noctalia.state.watch("deskclock.media", function(value)
  mediaText = type(value) == "string" and value or ""
  if not mediaInfo and mediaText == "" then
    hoveredCtrl = nil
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
