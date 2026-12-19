--!nonstrict
-- CPU pill next to the clock (hover shows temperature and RAM); hidden while the stats are already on the bar.

local common = require("./lib/common.luau")

local STATS_POLL_MS = 3000
local ECO_STATS_POLL_MS = 5000
local HIDDEN_POLL_MS = 3600000
local hovered = false
local lastSig = nil
local lastVisible = nil
local lastEco = common.isEco()

local function render(force)
  if common.locked() then
    noctalia.setUpdateInterval(HIDDEN_POLL_MS)
    return
  end
  local outName = barWidget.outputName and barWidget.outputName() or nil
  if not common.covered(outName) then
    if lastVisible ~= false then
      barWidget.setVisible(false)
      lastVisible = false
    end
    lastSig = nil
    noctalia.setUpdateInterval(HIDDEN_POLL_MS)
    return
  end
  if lastVisible ~= true then
    barWidget.setVisible(true)
    lastVisible = true
  end
  noctalia.setUpdateInterval(common.isEco() and ECO_STATS_POLL_MS or STATS_POLL_MS)
  local s = common.stats()
  local sig = (hovered and "H|" or "N|") .. s.cpu .. "|" .. (s.cpuColor or "")
  if hovered then
    sig = sig .. "|" .. s.temp .. "|" .. (s.tempColor or "") .. "|" .. s.ram .. "|" .. (s.ramColor or "")
  end
  if not force and lastSig == sig then
    return
  end
  lastSig = sig
  local items = { common.stat("cpu", s.cpu, s.cpuColor) }
  if hovered then
    table.insert(items, common.stat("temperature", s.temp, s.tempColor))
    table.insert(items, common.stat("cpu-2", s.ram, s.ramColor))
  end
  barWidget.render(ui.row({ gap = 12, align = "center", onHover = "onHover" }, items))
end

function onHover(state)
  hovered = state == "true"
  render(true)
end

function update()
  render(false)
end

function onClick()
  noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center", "system" })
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
