--!nonstrict
-- Clock while a window covers the desktop clock; CPU / temperature / RAM otherwise.

local common = require("./lib/common.luau")

local STATS_POLL_MS = 6000
local ECO_STATS_POLL_MS = 10000
local LOCKED_POLL_MS = 3600000
local setIntervalOnce = common.makeIntervalSetter()
local statsBuf = {}
local cachedOutput = nil
local lastCovered = nil
local lastMode = nil
local lastTime = nil
local lastSig = nil
local lastEco = common.isEco()
local lastLocked = common.locked()

local function getOutput()
  if cachedOutput == nil and barWidget.outputName then
    cachedOutput = barWidget.outputName()
  end
  return cachedOutput
end

local function render(force)
  if lastLocked then
    setIntervalOnce(LOCKED_POLL_MS)
    return
  end
  local isCovered = common.covered(getOutput())
  lastCovered = isCovered
  if isCovered then
    local datePart = noctalia.formatTime("{:%a · %d %b}")
    local timePart = noctalia.formatTime("{:%H:%M}")
    local timeSig = datePart .. "|" .. timePart
    setIntervalOnce(common.msToNextMinute())
    if not force and lastMode == "clock" and lastTime == timeSig then
      return
    end
    lastMode = "clock"
    lastTime = timeSig
    lastSig = nil
    barWidget.render(ui.row({ gap = 6, align = "center" }, {
      ui.label({
        text = datePart,
        fontFamily = "Adwaita Sans",
        fontWeight = "medium",
        color = "on_surface/0.74",
      }),
      ui.row({ width = 3, height = 3, radius = 999, fill = "primary/0.80" }, {}),
      ui.label({
        text = timePart,
        fontFamily = "Adwaita Sans",
        fontWeight = "bold",
        color = "on_surface",
      }),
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
    barWidget.render(ui.row({ gap = 8, align = "center" }, {
      common.stat("cpu", s.cpu, s.cpuColor),
      common.sepDot(),
      common.stat("temperature", s.temp, s.tempColor),
      common.sepDot(),
      common.stat("cpu-2", s.ram, s.ramColor),
    }))
  end
end

function update()
  render(false)
end

-- Same targets as the built-in clock and sysmon widgets
function onClick()
  local tab = common.covered(getOutput()) and "calendar" or "system"
  noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center", tab })
end

function onRightClick()
  noctalia.runAsync({ "uwsm", "app", "--", "kitty", "--class", "tonal-btop-float", "--title", "System Monitor", "-e", "btop" })
end

noctalia.state.watch("deskclock.covered", function()
  if lastLocked then
    return
  end
  local isCovered = common.covered(getOutput())
  if isCovered ~= lastCovered then
    render(false)
  end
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
    if not lastLocked and lastMode ~= "clock" then
      render(false)
    end
  end
end)

render(true)
