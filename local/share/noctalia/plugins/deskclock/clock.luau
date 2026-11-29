--!nonstrict
-- Desktop tile: date, time, and one icon per app with unread notifications.

local common = require("./lib/common.luau")

local apps = noctalia.state.get("deskclock.apps") or {}
local hoveredKey = nil
local lastDate = nil
local lastTime = nil

local function findHoveredApp()
  if hoveredKey == nil then
    return nil
  end
  for _, app in ipairs(apps) do
    if app.name == hoveredKey then
      return app
    end
  end
  return nil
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
      local iconWidget
      if app.icon then
        iconWidget = ui.image({ key = app.name, path = app.icon, width = 22, height = 22 })
      else
        iconWidget = ui.glyph({ key = app.name, name = "bell", size = 20 })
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

      local appName = app.name
      table.insert(icons, ui.row({
        key = appName,
        gap = 4,
        align = "center",
        onHover = function(state)
          local nextKey = (state == "true") and appName or nil
          if nextKey ~= hoveredKey then
            hoveredKey = nextKey
            render(true)
          end
        end,
      }, itemChildren))
    end

    table.insert(rows, ui.row({
      gap = 10,
      align = "center",
      justify = "center",
      onClick = "onIconsClicked",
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

  desktopWidget.render(ui.column({ gap = 6, align = "center", justify = "center" }, rows))
end

local function scheduleNextMinute()
  noctalia.setUpdateInterval(common.msToNextMinute())
end

function update()
  render(false)
  scheduleNextMinute()
end

function onIconsClicked()
  hoveredKey = nil
  noctalia.state.set("deskclock.cmd", "clear:" .. tostring(noctalia.nowMs()))
  noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center", "notifications" })
end

noctalia.state.watch("deskclock.apps", function(value)
  apps = value or {}
  if #apps == 0 or findHoveredApp() == nil then
    hoveredKey = nil
  end
  render(true)
end)

scheduleNextMinute()
render(true)
