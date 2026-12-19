--!nonstrict
-- Clock while a window covers the desktop clock; CPU / temperature / RAM otherwise.

local common = require("./lib/common.luau")

local STATS_POLL_MS = 3000
local ECO_STATS_POLL_MS = 5000
local LOCKED_POLL_MS = 3600000
local setIntervalOnce = common.makeIntervalSetter()
local statsBuf = {}
local lastMode = nil
local lastTime = nil
local lastSig = nil
local lastEco = common.isEco()
local lastLocked = common.locked()

local function render(force)
  if lastLocked then
    setIntervalOnce(LOCKED_POLL_MS)
    return
  end
  local outName = barWidget.outputName and barWidget.outputName() or nil
  local isCovered = common.covered(outName)
  if isCovered then
    local timeStr = noctalia.formatTime("{:%a, %d/%m/%y %H:%M}")
    setIntervalOnce(common.msToNextMinute())
    if not force and lastMode == "clock" and lastTime == timeStr then
      return
    end
    lastMode = "clock"
    lastTime = timeStr
    lastSig = nil
    barWidget.render(ui.label({
      text = timeStr,
      fontFamily = "Adwaita Sans",
      fontWeight = "semibold",
    }))
  else
    setIntervalOnce(lastEco and ECO_STATS_POLL_MS or STATS_POLL_MS)
    local s = common.stats(statsBuf, true)
    local sig = s.cpu .. "|" .. (s.cpuColor or "") .. "|" .. s.temp .. "|" .. (s.tempColor or "") .. "|" .. s.ram .. "|" .. (s.ramColor or "")
    if not force and lastMode == "stats" and lastSig == sig then
      return
    end
    lastMode = "stats"
    lastTime = nil
    lastSig = sig
    barWidget.render(ui.row({ gap = 12, align = "center" }, {
      common.stat("cpu", s.cpu, s.cpuColor),
      common.stat("temperature", s.temp, s.tempColor),
      common.stat("cpu-2", s.ram, s.ramColor),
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
  render(false)
end)

noctalia.state.watch("deskclock.locked", function(value)
  local locked = value == true
  if locked ~= lastLocked then
    lastLocked = locked
    render(not locked)
  end
end)

noctalia.state.watch("deskclock.status", function(value)
  local eco = type(value) == "table" and value.eco == true
  if eco ~= lastEco then
    lastEco = eco
    render(false)
  end
end)

render(true)
