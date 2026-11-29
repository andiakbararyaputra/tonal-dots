--!nonstrict
-- Shared formatting for the bar widgets.

local M = {}

function M.covered(output)
  local value = noctalia.state.get("deskclock.covered")
  if type(value) == "table" then
    local name = output or (barWidget and barWidget.outputName and barWidget.outputName()) or "eDP-1"
    return value[name] ~= false
  end
  return value ~= false
end

function M.msToNextMinute()
  local sec = tonumber(noctalia.formatTime("{:%S}")) or 0
  return math.max(1000, (60 - sec) * 1000 + 250)
end

function M.stats()
  local s = noctalia.systemStats()
  local out = { cpu = "--%", temp = "--°C", ram = "-- GiB" }
  if s == nil then
    return out
  end
  if s.cpu and s.cpu.usagePercent then
    out.cpu = string.format("%d%%", math.floor(s.cpu.usagePercent + 0.5))
  end
  if s.cpu and s.cpu.tempC then
    out.temp = string.format("%d°C", math.floor(s.cpu.tempC + 0.5))
  end
  if s.ram and s.ram.usedMb then
    out.ram = string.format("%.1f GiB", s.ram.usedMb / 1024)
  end
  return out
end

function M.stat(glyph, text)
  return ui.row({ gap = 6, align = "center" }, {
    ui.glyph({ name = glyph, size = 15 }),
    ui.label({ text = text }),
  })
end

return M
