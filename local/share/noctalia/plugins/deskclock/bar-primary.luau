--!nonstrict
-- Clock while a window covers the desktop clock; CPU / temperature / RAM otherwise.

local common = require("./lib/common.luau")

local STATS_POLL_MS = 3000
local ECO_STATS_POLL_MS = 5000
local LOCKED_POLL_MS = 3600000
local lastMode = nil
local lastTime = nil
local lastSig = nil
local lastEco = common.isEco()

local function render(force)
  if common.locked() then
    noctalia.setUpdateInterval(LOCKED_POLL_MS)
    return
  end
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
    lastSig = nil
    barWidget.render(ui.label({
      text = timeStr,
      fontFamily = "JetBrainsMono Nerd Font Propo",
      fontWeight = "semibold",
    }))
  else
    noctalia.setUpdateInterval(common.isEco() and ECO_STATS_POLL_MS or STATS_POLL_MS)
    local s = common.stats()
    local sig = table.concat({ s.cpu, s.cpuColor or "", s.temp, s.tempColor or "", s.ram, s.ramColor or "" }, "|")
    if not force and lastMode == "stats" and lastSig == sig then
      return
    end
    lastMode = "stats"
    lastTime = nil
    lastSig = sig
    barWidget.render(ui.row({ gap = 14, align = "center" }, {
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
  render(true)
end)

noctalia.state.watch("deskclock.locked", function()
  render(true)
end)

noctalia.state.watch("deskclock.status", function()
  local eco = common.isEco()
  if eco ~= lastEco then
    lastEco = eco
    render(false)
  end
end)

render(true)
