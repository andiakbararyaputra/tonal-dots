--!nonstrict
-- CPU pill next to the clock (hover shows temperature and RAM); hidden while the stats are already on the bar.

local common = require("./lib/common.luau")

local STATS_POLL_MS = 3000
local HIDDEN_POLL_MS = 3600000
local hovered = false

local function render()
  local outName = barWidget.outputName and barWidget.outputName() or nil
  if not common.covered(outName) then
    barWidget.setVisible(false)
    noctalia.setUpdateInterval(HIDDEN_POLL_MS)
    return
  end
  barWidget.setVisible(true)
  noctalia.setUpdateInterval(STATS_POLL_MS)
  local s = common.stats()
  local items = { common.stat("cpu", s.cpu) }
  if hovered then
    table.insert(items, common.stat("temperature", s.temp))
    table.insert(items, common.stat("cpu-2", s.ram))
  end
  barWidget.render(ui.row({ gap = 12, align = "center", onHover = "onHover" }, items))
end

function onHover(state)
  hovered = state == "true"
  render()
end

function update()
  render()
end

function onClick()
  noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center", "system" })
end

noctalia.state.watch("deskclock.covered", function()
  render()
end)

render()
