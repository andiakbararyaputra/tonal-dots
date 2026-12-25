--!nonstrict
-- Vertical editorial media rail for the right-edge floating glass bar.
-- Zero-polling: driven purely by deskclock.mediaInfo / deskclock.media state.

local common = require("./lib/common.luau")

local IDLE_POLL_MS = 3600000
local MAX_SPINE_PX = 200
local MIN_SPINE_PX = 48
local setIntervalOnce = common.makeIntervalSetter()

local mediaText = noctalia.state.get("deskclock.media")
if type(mediaText) ~= "string" then
  mediaText = ""
end
local mediaInfo = noctalia.state.get("deskclock.mediaInfo")
if type(mediaInfo) ~= "table" or type(mediaInfo.title) ~= "string" or mediaInfo.title == "" then
  mediaInfo = nil
end
local lastLocked = common.locked()
local hoveredCtrl = nil
local lastVisible = nil
local lastSig = nil

local function buildActiveMedia()
  if mediaInfo then
    local title = mediaInfo.title
    local artist = type(mediaInfo.artist) == "string" and mediaInfo.artist or ""
    local art = type(mediaInfo.art) == "string" and mediaInfo.art or ""
    return { title = title, artist = artist, art = art }, title .. "\001" .. artist .. "\001" .. art
  elseif mediaText ~= "" then
    return { title = mediaText, artist = "", art = "" }, mediaText .. "\001\001"
  end
  return nil, ""
end

local activeMedia, mediaSig = buildActiveMedia()
local render

local function setHoveredCtrl(id, state)
  local nextCtrl = (state == "true") and id or nil
  if nextCtrl ~= hoveredCtrl then
    hoveredCtrl = nextCtrl
    render(false)
  end
end

function onMediaCardHover(state) setHoveredCtrl("card", state) end
function onMediaPrevHover(state) setHoveredCtrl("prev", state) end
function onMediaToggleHover(state) setHoveredCtrl("toggle", state) end
function onMediaNextHover(state) setHoveredCtrl("next", state) end

function onMediaCardClick()
  noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center" })
end
function onMediaPrevClick()
  noctalia.runAsync({ "noctalia", "msg", "media", "previous" })
end
function onMediaToggleClick()
  noctalia.runAsync({ "noctalia", "msg", "media", "toggle" })
end
function onMediaNextClick()
  noctalia.runAsync({ "noctalia", "msg", "media", "next" })
end

local function ctrlPill(id, glyph, hoverCb, clickCb, isPrimary)
  local isHovered = (hoveredCtrl == id)
  local fill
  local fg
  if isPrimary then
    fill = isHovered and "primary" or "primary/0.88"
    fg = "on_primary"
  else
    fill = isHovered and "surface_container_highest/0.92" or "surface_container/0.32"
    fg = isHovered and "on_surface" or "on_surface/0.78"
  end
  return ui.row({
    key = "rail-" .. id,
    width = 24,
    height = 24,
    radius = 999,
    fill = fill,
    align = "center",
    justify = "center",
    onHover = hoverCb,
    onClick = clickCb,
  }, {
    ui.glyph({ name = glyph, size = 12, color = fg }),
  })
end

-- Estimate horizontal rendered width (in logical px at 11px Adwaita Sans semibold)
-- so the vertical spine box reserves exact height for the 90-degree rotated label.
local function estimateTextPx(text)
  local px = 0
  for _, cp in utf8.codes(text) do
    if cp >= 0x2E80 then
      px += 11.5
    elseif cp == 32 or cp == 46 or cp == 44 or cp == 58 or cp == 59 or cp == 39 or cp == 33 or cp == 124 or cp == 105 or cp == 108 or cp == 73 or cp == 49 then
      px += 3.8
    elseif cp == 77 or cp == 87 or cp == 109 or cp == 119 or cp == 64 or cp == 37 or cp == 38 then
      px += 8.6
    elseif cp >= 65 and cp <= 90 then
      px += 7.5
    elseif cp == 0x00B7 or cp == 0x2026 then
      px += 6.5
    else
      px += 6.4
    end
  end
  return math.ceil(px)
end

local function buildSpine(media)
  local text = media.title or ""
  if media.artist ~= "" and estimateTextPx(text) < 120 then
    text = text .. " · " .. media.artist
  end
  local est = estimateTextPx(text)
  local height = math.min(MAX_SPINE_PX, math.max(MIN_SPINE_PX, est + 10))
  return text, height
end

render = function(force)
  setIntervalOnce(IDLE_POLL_MS)
  if lastLocked then
    return
  end

  if not activeMedia then
    if lastVisible ~= false then
      lastVisible = false
      lastSig = "hidden"
      barWidget.setVisible(false)
    end
    return
  end

  local sig = mediaSig .. "\002" .. (hoveredCtrl or "")
  if not force and lastVisible == true and sig == lastSig then
    return
  end
  lastSig = sig

  local cardHovered = (hoveredCtrl == "card")
  local thumb
  if activeMedia.art ~= "" then
    thumb = ui.row({
      width = 28,
      height = 28,
      radius = 9,
      clip = true,
      fill = "surface_container/0.55",
      align = "center",
      justify = "center",
      onHover = "onMediaCardHover",
      onClick = "onMediaCardClick",
    }, {
      ui.image({
        key = activeMedia.art .. "|" .. activeMedia.title,
        path = activeMedia.art,
        width = 28,
        height = 28,
      }),
    })
  else
    thumb = ui.row({
      width = 28,
      height = 28,
      radius = 9,
      fill = cardHovered and "primary/0.30" or "primary/0.18",
      align = "center",
      justify = "center",
      onHover = "onMediaCardHover",
      onClick = "onMediaCardClick",
    }, {
      ui.glyph({ name = "music", size = 14, color = "primary" }),
    })
  end

  local spineText, spineHeight = buildSpine(activeMedia)
  local spineLabel = ui.row({
    height = spineHeight,
    align = "center",
    justify = "center",
    onHover = "onMediaCardHover",
    onClick = "onMediaCardClick",
  }, {
    ui.label({
      text = spineText,
      fontSize = 11,
      fontWeight = "semibold",
      fontFamily = "Adwaita Sans",
      color = cardHovered and "primary" or "on_surface/0.94",
      maxLines = 1,
      maxWidth = spineHeight - 12,
      rotation = 90,
    }),
  })

  local controls = ui.column({ gap = 5, align = "center", justify = "center" }, {
    ctrlPill("prev", "player-skip-back", "onMediaPrevHover", "onMediaPrevClick", false),
    ctrlPill("toggle", "player-pause", "onMediaToggleHover", "onMediaToggleClick", true),
    ctrlPill("next", "player-skip-forward", "onMediaNextHover", "onMediaNextClick", false),
  })

  if lastVisible ~= true then
    lastVisible = true
    barWidget.setVisible(true)
  end

  barWidget.render(ui.column({
    gap = 8,
    paddingV = 6,
    align = "center",
    justify = "center",
  }, {
    thumb,
    ui.row({ width = 12, height = 2, radius = 999, fill = "primary/0.45" }, {}),
    spineLabel,
    ui.row({ width = 12, height = 2, radius = 999, fill = "on_surface/0.18" }, {}),
    controls,
  }))
end

function update()
  setIntervalOnce(IDLE_POLL_MS)
end

noctalia.state.watch("deskclock.mediaInfo", function(value)
  mediaInfo = (type(value) == "table" and type(value.title) == "string" and value.title ~= "") and value or nil
  activeMedia, mediaSig = buildActiveMedia()
  if not activeMedia then
    hoveredCtrl = nil
  end
  render(false)
end)

noctalia.state.watch("deskclock.media", function(value)
  mediaText = type(value) == "string" and value or ""
  if not mediaInfo then
    activeMedia, mediaSig = buildActiveMedia()
    if not activeMedia then
      hoveredCtrl = nil
    end
    render(false)
  end
end)

noctalia.state.watch("deskclock.locked", function(value)
  local locked = value == true
  if locked ~= lastLocked then
    lastLocked = locked
    if not locked then
      render(true)
    end
  end
end)

render(true)
