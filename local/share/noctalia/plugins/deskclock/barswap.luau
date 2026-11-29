--!nonstrict
-- Tracks per-output overlap between mapped windows and Desk Clock desktop widgets,
-- updating deskclock.covered so each monitor's bar swaps independently.

local FALLBACK_WIDGETS = {
  "desktop_widgets.widget.deskclock",
  "desktop_widgets.widget.deskclock_hdmi",
}
local FLOATING_POLL_MS = 3000
local IDLE_POLL_MS = 60000

local LAYOUT_EVENTS = {
  "workspace>>",
  "workspacev2>>",
  "focusedmon>>",
  "focusedmonv2>>",
  "openwindow>>",
  "closewindow>>",
  "movewindow>>",
  "movewindowv2>>",
  "changefloatingmode>>",
  "fullscreen>>",
  "activespecial>>",
  "pin>>",
  "monitoradded>>",
  "monitoraddedv2>>",
  "monitorremoved>>",
  "monitorremovedv2>>",
}

local busy = false
local rerun = false
local covered = {} -- output name -> bool

local function toRect(w)
  if type(w) ~= "table" then
    return nil
  end
  local bw, bh = w.box_width or 0, w.box_height or 0
  if bw <= 0 or bh <= 0 then
    return nil
  end
  return {
    x = (w.cx or 0) - bw / 2,
    y = (w.cy or 0) - bh / 2,
    w = bw,
    h = bh,
    output = w.output,
  }
end

local function clockRects()
  local byOutput = {}
  local any = false
  local widgets = noctalia.getSetting("desktop_widgets.widget")
  if type(widgets) == "table" then
    for _, w in pairs(widgets) do
      if type(w) == "table" and w.type == "andiakbar/deskclock:clock" then
        local r = toRect(w)
        if r and r.output then
          byOutput[r.output] = r
          any = true
        end
      end
    end
  end
  if not any then
    for _, key in ipairs(FALLBACK_WIDGETS) do
      local r = toRect(noctalia.getSetting(key))
      if r and r.output then
        byOutput[r.output] = r
      end
    end
  end
  return byOutput
end

local function overlaps(c, r)
  local x, y, w, h = c.at[1], c.at[2], c.size[1], c.size[2]
  return x < r.x + r.w and x + w > r.x and y < r.y + r.h and y + h > r.y
end

local function apply(nextCovered)
  local changed = false
  for k, v in pairs(nextCovered) do
    if covered[k] ~= v then
      changed = true
      break
    end
  end
  if not changed then
    for k, _ in pairs(covered) do
      if nextCovered[k] == nil then
        changed = true
        break
      end
    end
  end
  if not changed then
    return
  end
  covered = nextCovered
  noctalia.state.set("deskclock.covered", nextCovered)
end

local function isLayoutEvent(line)
  for _, prefix in ipairs(LAYOUT_EVENTS) do
    if string.sub(line, 1, #prefix) == prefix then
      return true
    end
  end
  return false
end

local function evaluate()
  if busy then
    rerun = true
    return
  end
  local rects = clockRects()
  busy = true
  rerun = false
  local cmd = "printf '{\"monitors\":'; hyprctl -j monitors; printf ',\"clients\":'; hyprctl -j clients; printf '}'"
  noctalia.runAsync(cmd, function(result)
    busy = false
    if result.exitCode == 0 then
      local data = noctalia.json.decode(result.stdout)
      if data ~= nil and data.monitors and data.clients then
        local nextCovered = {}
        local hasFloating = false
        for _, m in ipairs(data.monitors) do
          local rect = rects[m.name]
          if rect == nil then
            nextCovered[m.name] = true
          else
            local visible = {}
            visible[m.activeWorkspace.id] = true
            if m.specialWorkspace and m.specialWorkspace.id then
              visible[m.specialWorkspace.id] = true
            end
            local abs = { x = rect.x + m.x, y = rect.y + m.y, w = rect.w, h = rect.h }
            local hit = false
            for _, c in ipairs(data.clients) do
              if c.mapped and not c.hidden and visible[c.workspace.id] then
                if c.floating then
                  hasFloating = true
                end
                if overlaps(c, abs) then
                  hit = true
                end
              end
            end
            nextCovered[m.name] = hit
          end
        end
        apply(nextCovered)
        noctalia.setUpdateInterval(hasFloating and FLOATING_POLL_MS or IDLE_POLL_MS)
      end
    end
    if rerun then
      rerun = false
      evaluate()
    end
  end)
end

function update()
  evaluate()
end

local runtime = noctalia.getenv("XDG_RUNTIME_DIR")
local signature = noctalia.getenv("HYPRLAND_INSTANCE_SIGNATURE")
if runtime and signature then
  noctalia.runStream(
    "socat -U - UNIX-CONNECT:" .. runtime .. "/hypr/" .. signature .. "/.socket2.sock",
    function(line)
      if isLayoutEvent(line) then
        evaluate()
      end
    end
  )
else
  noctalia.log("deskclock: Hyprland socket not found; polling only")
end

noctalia.setUpdateInterval(IDLE_POLL_MS)
evaluate()
