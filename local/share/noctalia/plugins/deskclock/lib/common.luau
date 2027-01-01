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

function M.makeIntervalSetter()
  local lastMs = nil
  return function(ms)
    if lastMs ~= ms then
      lastMs = ms
      noctalia.setUpdateInterval(ms)
    end
  end
end

function M.stats(out, includeDetails)
  local s = noctalia.systemStats()
  local dst = out or {}
  dst.cpu = "--%"
  dst.cpuColor = nil
  if includeDetails ~= false then
    dst.temp = "--°C"
    dst.ram = "-- GiB"
    dst.tempColor = nil
    dst.ramColor = nil
  end
  if s == nil then
    return dst
  end
  local cpu = s.cpu
  if cpu and cpu.usagePercent then
    local cpuPct = cpu.usagePercent
    dst.cpu = string.format("%d%%", math.floor(cpuPct + 0.5))
    if cpuPct >= 85 then
      dst.cpuColor = "error"
    elseif cpuPct >= 65 then
      dst.cpuColor = "tertiary"
    end
  end
  if includeDetails == false then
    return dst
  end
  if cpu and cpu.tempC then
    local tempC = cpu.tempC
    dst.temp = string.format("%d°C", math.floor(tempC + 0.5))
    if tempC >= 85 then
      dst.tempColor = "error"
    elseif tempC >= 72 then
      dst.tempColor = "tertiary"
    end
  end
  local ram = s.ram
  if ram and ram.usedMb then
    dst.ram = string.format("%.1f GiB", ram.usedMb / 1024)
    if ram.totalMb and ram.totalMb > 0 then
      local ramPct = (ram.usedMb / ram.totalMb) * 100
      if ramPct >= 85 then
        dst.ramColor = "error"
      elseif ramPct >= 75 then
        dst.ramColor = "tertiary"
      end
    end
  end
  return dst
end

function M.sepDot()
  return ui.row({ width = 3, height = 3, radius = 999, fill = "on_surface/0.24" }, {})
end

function M.stat(glyph, text, color)
  return ui.row({ gap = 5, align = "center" }, {
    ui.glyph({
      name = glyph,
      size = 14,
      color = color or "primary/0.88",
    }),
    ui.label({
      text = text,
      fontFamily = "Adwaita Sans",
      fontWeight = "semibold",
      color = color or "on_surface/0.92",
    }),
  })
end

return M
