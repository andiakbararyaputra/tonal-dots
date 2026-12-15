--!nonstrict
-- Desktop tile: date, time, clickable unread-notification app icons, and subtle Now Playing line.

local common = require("./lib/common.luau")

local apps = noctalia.state.get("deskclock.apps") or {}
local mediaText = noctalia.state.get("deskclock.media") or ""
local hoveredKey = nil
local lastDate = nil
local lastTime = nil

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
  if not force and dateStr == lastDate and timeStr == lastTime then
    return
  end
  lastDate = dateStr
  lastTime = timeStr

  local rows = {
    ui.label({
      text = dateStr,
      fontSize = 17,
      color = "on_surface/0.8",
    }),
    ui.label({
      text = timeStr,
      fontSize = 64,
      fontWeight = "bold",
      fontFamily = "JetBrainsMono Nerd Font Propo",
      color = "on_surface",
    }),
  }

  if #apps > 0 then
    local icons = {}
    for _, app in ipairs(apps) do
      local appKey = app.key or string.lower(app.name or "")
      local appName = app.name or appKey
      local iconWidget
      if app.icon then
        iconWidget = ui.image({ key = appKey, path = app.icon, width = 22, height = 22 })
      else
        iconWidget = ui.glyph({ key = appKey, name = "bell", size = 20 })
      end

      local itemChildren = { iconWidget }
      local count = app.count or 1
      if count > 1 then
        table.insert(itemChildren, ui.row({
          fill = "primary/0.85",
          radius = 8,
          paddingH = 5,
          align = "center",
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
        gap = 4,
        align = "center",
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
      gap = 10,
      align = "center",
      justify = "center",
    }, icons))

    local hovered = findHoveredApp()
    if hovered then
      local count = hovered.count or 1
      local caption = count > 1 and (hovered.name .. " · " .. tostring(count)) or hovered.name
      table.insert(rows, ui.label({
        text = caption,
        fontSize = 12,
        color = "on_surface/0.75",
      }))
    end
  end

  if type(mediaText) == "string" and mediaText ~= "" then
    table.insert(rows, ui.row({
      gap = 6,
      align = "center",
      justify = "center",
      onClick = "onMediaClicked",
    }, {
      ui.glyph({ name = "music", size = 13, color = "primary" }),
      ui.label({
        text = mediaText,
        fontSize = 13,
        color = "on_surface/0.78",
        maxLines = 1,
        maxWidth = 400,
      }),
    }))
  end

  desktopWidget.render(ui.column({ gap = 6, align = "center", justify = "center" }, rows))
end

local function scheduleNextMinute()
  noctalia.setUpdateInterval(common.msToNextMinute())
end

function update()
  render(false)
  scheduleNextMinute()
end

function onMediaClicked()
  noctalia.runAsync({ "noctalia", "msg", "media", "toggle" })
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
  render(true)
end)

scheduleNextMinute()
render(true)
