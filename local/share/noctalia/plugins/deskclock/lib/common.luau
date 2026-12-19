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

function M.locked()
  return noctalia.state.get("deskclock.locked") == true
end

function M.isEco()
  local s = noctalia.state.get("deskclock.status")
  return type(s) == "table" and s.eco == true
end

function M.formatDuration(sec)
  local total = math.max(0, math.floor(tonumber(sec) or 0))
  local mins = math.floor(total / 60)
  local rem = total % 60
  return string.format("%02d:%02d", mins, rem)
end

function M.msToNextMinute()
  local sec = tonumber(noctalia.formatTime("{:%S}")) or 0
  return math.max(1000, (60 - sec) * 1000 + 250)
end

function M.stats()
  local s = noctalia.systemStats()
  local out = {
    cpu = "--%",
    temp = "--°C",
    ram = "-- GiB",
    cpuColor = nil,
    tempColor = nil,
    ramColor = nil,
  }
  if s == nil then
    return out
  end
  if s.cpu and s.cpu.usagePercent then
    local cpuPct = s.cpu.usagePercent
    out.cpu = string.format("%d%%", math.floor(cpuPct + 0.5))
    if cpuPct >= 85 then
      out.cpuColor = "error"
    elseif cpuPct >= 65 then
      out.cpuColor = "tertiary"
    end
  end
  if s.cpu and s.cpu.tempC then
    local tempC = s.cpu.tempC
    out.temp = string.format("%d°C", math.floor(tempC + 0.5))
    if tempC >= 85 then
      out.tempColor = "error"
    elseif tempC >= 72 then
      out.tempColor = "tertiary"
    end
  end
  if s.ram and s.ram.usedMb then
    out.ram = string.format("%.1f GiB", s.ram.usedMb / 1024)
    if s.ram.totalMb and s.ram.totalMb > 0 then
      local ramPct = (s.ram.usedMb / s.ram.totalMb) * 100
      if ramPct >= 85 then
        out.ramColor = "error"
      elseif ramPct >= 75 then
        out.ramColor = "tertiary"
      end
    end
  end
  return out
end

function M.stat(glyph, text, color)
  local glyphProps = { name = glyph, size = 15 }
  local labelProps = { text = text }
  if color ~= nil then
    glyphProps.color = color
    labelProps.color = color
  end
  return ui.row({ gap = 6, align = "center" }, {
    ui.glyph(glyphProps),
    ui.label(labelProps),
  })
end

return M
