--!nonstrict
-- Clock while a window covers the desktop clock; CPU / temperature / RAM otherwise.

local common = require("./lib/common.luau")

local STATS_POLL_MS = 3000
local lastMode = nil
local lastTime = nil

local function render(force)
  local outName = barWidget.outputName and barWidget.outputName() or nil
  local isCovered = common.covered(outName)
  if isCovered then
    local timeStr = noctalia.formatTime("{:%a, %d/%m/%y %H:%M}")
    noctalia.setUpdateInterval(common.msToNextMinute())
    if not force and lastMode == "clock" and lastTime == timeStr then
      return
    end
    lastMode = "clock"
    lastTime = timeStr
    barWidget.render(ui.label({
      text = timeStr,
      fontFamily = "JetBrainsMono Nerd Font Propo",
      fontWeight = "semibold",
    }))
  else
    noctalia.setUpdateInterval(STATS_POLL_MS)
    lastMode = "stats"
    lastTime = nil
    local s = common.stats()
    barWidget.render(ui.row({ gap = 14, align = "center" }, {
      common.stat("cpu", s.cpu),
      common.stat("temperature", s.temp),
      common.stat("cpu-2", s.ram),
    }))
  end
end

function update()
  render(false)
end

-- Same targets as the built-in clock and sysmon widgets
function onClick()
  local outName = barWidget.outputName and barWidget.outputName() or nil
  local tab = common.covered(outName) and "calendar" or "system"
  noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center", tab })
end

noctalia.state.watch("deskclock.covered", function()
  render(true)
end)

render(true)
