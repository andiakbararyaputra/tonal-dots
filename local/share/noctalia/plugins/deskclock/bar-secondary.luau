--!nonstrict
-- CPU pill next to the clock (hover shows temperature and RAM); hidden while the stats are already on the bar.

local common = require("./lib/common.luau")

local STATS_POLL_MS = 8000
local ECO_STATS_POLL_MS = 12000
local HIDDEN_POLL_MS = 3600000
local setIntervalOnce = common.makeIntervalSetter()
local statsBuf = {}
local cachedOutput = nil
local lastCovered = nil
local hovered = false
local lastSig = nil
local lastVisible = nil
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
    setIntervalOnce(HIDDEN_POLL_MS)
    return
  end
  local isCovered = common.covered(getOutput())
  lastCovered = isCovered
  if not isCovered then
    if lastVisible ~= false then
      barWidget.setVisible(false)
      lastVisible = false
    end
    lastSig = nil
    setIntervalOnce(HIDDEN_POLL_MS)
    return
  end
  if lastVisible ~= true then
    barWidget.setVisible(true)
    lastVisible = true
  end
  setIntervalOnce(lastEco and ECO_STATS_POLL_MS or STATS_POLL_MS)
  local s = common.stats(statsBuf, hovered)
  local sig
  if hovered then
    sig = "H|" .. s.cpu .. "|" .. (s.cpuColor or "") .. "|" .. s.temp .. "|" .. (s.tempColor or "") .. "|" .. s.ram .. "|" .. (s.ramColor or "")
  else
    sig = "N|" .. s.cpu .. "|" .. (s.cpuColor or "")
  end
  if not force and lastSig == sig then
    return
  end
  lastSig = sig
  local items = { common.stat("cpu", s.cpu, s.cpuColor) }
  if hovered then
    items[2] = common.sepDot()
    items[3] = common.stat("temperature", s.temp, s.tempColor)
    items[4] = common.sepDot()
    items[5] = common.stat("cpu-2", s.ram, s.ramColor)
  end
  barWidget.render(ui.row({ gap = 8, align = "center", onHover = "onHover" }, items))
end

function onHover(state)
  local nextHovered = state == "true"
  if nextHovered ~= hovered then
    hovered = nextHovered
    render(false)
  end
end

function update()
  render(false)
end

function onClick()
  noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center", "system" })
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
    if not lastLocked and lastVisible == true then
      render(false)
    end
  end
end)

render(true)
