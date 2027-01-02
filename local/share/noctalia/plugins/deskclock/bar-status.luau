--!nonstrict
-- Contextual zero-polling status pill for the top bar; hidden when all modes are default.
-- Also hosts the zero-daemon multi-stage Pomodoro timer, active submap pill, live recording
-- indicator, and clickable workspace/window badges (polls at 1s ONLY while Pomodoro or REC runs).

local common = require("./lib/common.luau")

local IDLE_POLL_MS = 3600000
local ACTIVE_POLL_MS = 1000
local DEFAULT_POMO_MINS = 25
local SHORT_BREAK_MINS = 5
local LONG_BREAK_MINS = 15
local POMO_ROUNDS = 4
local IPC_DEBOUNCE_MS = 250
local EMPTY = {}
local setIntervalOnce = common.makeIntervalSetter()

local function getState()
  local s = noctalia.state.get("deskclock.status")
  return type(s) == "table" and s or EMPTY
end

local function getBadges()
  local b = noctalia.state.get("deskclock.badges")
  return type(b) == "table" and b or EMPTY
end

local function getPomo()
  local p = noctalia.state.get("deskclock.pomo")
  return type(p) == "table" and p or EMPTY
end

local function getSubmap()
  local sm = noctalia.state.get("deskclock.submap")
  return type(sm) == "string" and sm or ""
end

local function getRec()
  local r = noctalia.state.get("deskclock.rec")
  return type(r) == "table" and r or EMPTY
end

local curStatus = getState()
local curBadges = getBadges()
local curPomo = getPomo()
local curSubmap = getSubmap()
local curRec = getRec()
local lastLocked = common.locked()
local lastVisible = nil
local lastSig = nil
local lastStatusRaw = nil
local lastBadgesRaw = nil
local startupRecUpdatedAtMs = tonumber(curRec.updatedAtMs) or 0

local function nowEpochSec()
  local ms = noctalia.nowMs()
  if type(ms) == "number" and ms >= 1000000000000 then
    return math.floor(ms / 1000)
  end
  return tonumber(noctalia.formatTime("{:%s}")) or 0
end

local function isPomoRunning(p)
  return p.active == true and p.paused ~= true
end

local function isRecActive(r)
  return r.active == true
end

local function normalizePhase(phase)
  if phase == "short_break" or phase == "long_break" then
    return phase
  end
  return "focus"
end

local function clampRound(round)
  return math.max(1, math.min(POMO_ROUNDS, math.floor(tonumber(round) or 1)))
end

local function parseDurationMins(raw)
  local mins = tonumber(raw)
  if not mins or mins <= 0 then
    return DEFAULT_POMO_MINS
  end
  return math.min(180, math.max(1, math.floor(mins)))
end

local function phaseLabel(phase, round)
  if phase == "short_break" then
    return "Short Break"
  elseif phase == "long_break" then
    return "Long Break"
  end
  return "Focus " .. tostring(clampRound(round)) .. "/" .. tostring(POMO_ROUNDS)
end

local function enableManagedDnd()
  noctalia.runAsync({
    "sh",
    "-c",
    'noctalia msg notification-dnd-set on >/dev/null 2>&1; "$HOME/.config/noctalia/hooks/sync-status.sh" >/dev/null 2>&1',
  })
end

local function restoreManagedDnd()
  noctalia.runAsync({
    "sh",
    "-c",
    'noctalia msg notification-dnd-set off >/dev/null 2>&1; "$HOME/.config/noctalia/hooks/sync-status.sh" >/dev/null 2>&1',
  })
end

local function ensureManagedDndForFocus(cur)
  local dndOn = (curStatus.dnd == true)
  if cur and cur.managedDnd == true then
    if not dndOn then
      enableManagedDnd()
    end
    return true
  end
  if not dndOn then
    enableManagedDnd()
    return true
  end
  return false
end

local function writePomoSnapshot(p)
  local active = (p.active == true) and 1 or 0
  local paused = (p.paused == true) and 1 or 0
  local awaiting = (p.awaitingConfirm == true) and 1 or 0
  local phase = normalizePhase(p.phase)
  local round = clampRound(p.round)
  local completed = math.max(0, math.floor(tonumber(p.completedFocus) or 0))
  local remainingSec = math.max(0, math.floor(tonumber(p.remainingSec) or 0))
  local endEpoch = 0
  if active == 1 and paused == 0 and type(p.endAtMs) == "number" then
    local now = noctalia.nowMs()
    if type(now) == "number" and now >= 1000000000000 then
      endEpoch = math.floor(p.endAtMs / 1000)
    else
      endEpoch = nowEpochSec() + math.max(0, math.ceil((p.endAtMs - (tonumber(now) or 0)) / 1000))
    end
  end
  local line = string.format(
    "active=%d paused=%d awaiting=%d phase=%s round=%d completed=%d end_epoch=%d remaining_sec=%d",
    active,
    paused,
    awaiting,
    phase,
    round,
    completed,
    endEpoch,
    remainingSec
  )
  noctalia.runAsync({
    "sh",
    "-c",
    'f="${XDG_RUNTIME_DIR:-/tmp}/tonal-pomo-status"; printf "%s\\n" "$1" > "${f}.tmp.$$" && mv -f "${f}.tmp.$$" "$f"',
    "sh",
    line,
  })
end

local function setPomo(nextPomo, writeSnapshot)
  noctalia.state.set("deskclock.pomo", nextPomo)
  if writeSnapshot == true then
    writePomoSnapshot(nextPomo)
  end
end

local function clearPomo(writeSnapshot)
  setPomo({
    active = false,
    paused = false,
    awaitingConfirm = false,
    phase = "focus",
    round = 1,
    completedFocus = 0,
    focusMins = DEFAULT_POMO_MINS,
    remainingSec = 0,
    label = "",
    endAtMs = nil,
    managedDnd = false,
    updatedAtMs = noctalia.nowMs(),
  }, writeSnapshot)
end

local function notifyPhaseTransition(osdGlyph, osdText, notifyTitle, notifyBody, restoreDndFirst)
  noctalia.runAsync({ "noctalia", "msg", "osd-show", osdGlyph, osdText })
  if restoreDndFirst then
    noctalia.runAsync({
      "sh",
      "-c",
      'noctalia msg notification-dnd-set off >/dev/null 2>&1; "$HOME/.config/noctalia/hooks/sync-status.sh" >/dev/null 2>&1; notify-send -a "Desk Clock" -i "alarm-symbolic" "$1" "$2" >/dev/null 2>&1',
      "sh",
      notifyTitle,
      notifyBody,
    })
  else
    noctalia.runAsync({ "notify-send", "-a", "Desk Clock", "-i", "alarm-symbolic", notifyTitle, notifyBody })
  end
end

local function transitionFromFocus(cur, now, shouldNotify)
  local completed = math.max(0, math.floor(tonumber(cur.completedFocus) or 0)) + 1
  local focusMins = parseDurationMins(cur.focusMins)
  local isLong = (completed % POMO_ROUNDS) == 0
  local nextPhase = isLong and "long_break" or "short_break"
  local nextRound = isLong and POMO_ROUNDS or (completed % POMO_ROUNDS)
  local breakMins = isLong and LONG_BREAK_MINS or SHORT_BREAK_MINS
  local totalSec = breakMins * 60
  local wasManagedDnd = (cur.managedDnd == true)

  setPomo({
    active = true,
    paused = false,
    awaitingConfirm = false,
    phase = nextPhase,
    round = nextRound,
    completedFocus = completed,
    focusMins = focusMins,
    remainingSec = totalSec,
    label = phaseLabel(nextPhase, nextRound),
    endAtMs = now + totalSec * 1000,
    managedDnd = false,
    updatedAtMs = now,
  }, true)

  if shouldNotify then
    if isLong then
      notifyPhaseTransition(
        "mug",
        "Focus 4/4 Done — 15m Long Break",
        "Focus Cycle Complete (4/4)",
        "Long break (15 min) started.",
        wasManagedDnd
      )
    else
      notifyPhaseTransition(
        "coffee",
        "Focus " .. tostring(nextRound) .. "/4 Done — 5m Break",
        "Focus " .. tostring(nextRound) .. "/4 Complete",
        "Short break (5 min) started.",
        wasManagedDnd
      )
    end
  elseif wasManagedDnd then
    restoreManagedDnd()
  end
end

local function transitionFromBreak(cur, now, shouldNotify)
  local completed = math.max(0, math.floor(tonumber(cur.completedFocus) or 0))
  local focusMins = parseDurationMins(cur.focusMins)
  local nextRound = (completed % POMO_ROUNDS) + 1
  local totalSec = focusMins * 60

  setPomo({
    active = true,
    paused = true,
    awaitingConfirm = true,
    phase = "focus",
    round = nextRound,
    completedFocus = completed,
    focusMins = focusMins,
    remainingSec = totalSec,
    label = phaseLabel("focus", nextRound),
    endAtMs = nil,
    managedDnd = false,
    updatedAtMs = now,
  }, true)

  if shouldNotify then
    local msg = "Break Over — Ready for Focus #" .. tostring(nextRound)
    notifyPhaseTransition(
      "clock",
      msg,
      "Break Over",
      "Ready for Focus #" .. tostring(nextRound) .. ". Click pill to start.",
      false
    )
  end
end

local function startPomo(minsRaw, fromIpc)
  local mins = parseDurationMins(minsRaw)
  local now = noctalia.nowMs()
  local totalSec = mins * 60
  local nextEndAt = now + totalSec * 1000
  local cur = getPomo()
  if fromIpc then
    local updated = tonumber(cur.updatedAtMs) or 0
    if isPomoRunning(cur)
      and normalizePhase(cur.phase) == "focus"
      and clampRound(cur.round) == 1
      and parseDurationMins(cur.focusMins) == mins
      and (now - updated) < IPC_DEBOUNCE_MS
      and math.abs((tonumber(cur.endAtMs) or 0) - nextEndAt) < 2000
    then
      return
    end
  end
  local managedDnd = ensureManagedDndForFocus(cur)
  setPomo({
    active = true,
    paused = false,
    awaitingConfirm = false,
    phase = "focus",
    round = 1,
    completedFocus = 0,
    focusMins = mins,
    remainingSec = totalSec,
    label = phaseLabel("focus", 1),
    endAtMs = nextEndAt,
    managedDnd = managedDnd,
    updatedAtMs = now,
  }, true)
end

local function togglePomo(fromIpc)
  local cur = getPomo()
  local now = noctalia.nowMs()
  if fromIpc then
    local updated = tonumber(cur.updatedAtMs) or 0
    if (now - updated) < IPC_DEBOUNCE_MS then
      return
    end
  end
  if cur.active ~= true then
    startPomo(DEFAULT_POMO_MINS, false)
    return
  end
  local phase = normalizePhase(cur.phase)
  local round = clampRound(cur.round)
  local completed = math.max(0, math.floor(tonumber(cur.completedFocus) or 0))
  local focusMins = parseDurationMins(cur.focusMins)

  if cur.awaitingConfirm == true then
    local rem = math.max(1, math.floor(tonumber(cur.remainingSec) or (focusMins * 60)))
    local managedDnd = ensureManagedDndForFocus(cur)
    setPomo({
      active = true,
      paused = false,
      awaitingConfirm = false,
      phase = "focus",
      round = round,
      completedFocus = completed,
      focusMins = focusMins,
      remainingSec = rem,
      label = phaseLabel("focus", round),
      endAtMs = now + rem * 1000,
      managedDnd = managedDnd,
      updatedAtMs = now,
    }, true)
    return
  end

  if cur.paused == true then
    local rem = math.max(1, math.floor(tonumber(cur.remainingSec) or 0))
    local managedDnd = (cur.managedDnd == true)
    if phase == "focus" then
      managedDnd = ensureManagedDndForFocus(cur)
    end
    setPomo({
      active = true,
      paused = false,
      awaitingConfirm = false,
      phase = phase,
      round = round,
      completedFocus = completed,
      focusMins = focusMins,
      remainingSec = rem,
      label = cur.label or phaseLabel(phase, round),
      endAtMs = now + rem * 1000,
      managedDnd = managedDnd,
      updatedAtMs = now,
    }, true)
  else
    local endAt = tonumber(cur.endAtMs)
    local rem = endAt and math.max(1, math.ceil((endAt - now) / 1000)) or math.max(0, math.floor(tonumber(cur.remainingSec) or 0))
    setPomo({
      active = true,
      paused = true,
      awaitingConfirm = false,
      phase = phase,
      round = round,
      completedFocus = completed,
      focusMins = focusMins,
      remainingSec = rem,
      label = cur.label or phaseLabel(phase, round),
      endAtMs = nil,
      managedDnd = (cur.managedDnd == true),
      updatedAtMs = now,
    }, true)
  end
end

local function skipPomo(fromIpc)
  local cur = getPomo()
  local now = noctalia.nowMs()
  if fromIpc then
    local updated = tonumber(cur.updatedAtMs) or 0
    if (now - updated) < IPC_DEBOUNCE_MS then
      return
    end
  end
  if cur.active ~= true then
    return
  end
  local phase = normalizePhase(cur.phase)
  if phase == "focus" then
    transitionFromFocus(cur, now, true)
  else
    transitionFromBreak(cur, now, true)
  end
end

local function resetPomo(fromIpc)
  local cur = getPomo()
  local now = noctalia.nowMs()
  if fromIpc then
    local updated = tonumber(cur.updatedAtMs) or 0
    if cur.active ~= true and (now - updated) < IPC_DEBOUNCE_MS then
      return
    end
  end
  if cur.managedDnd == true then
    restoreManagedDnd()
  end
  clearPomo(true)
end

local function render()
  local s = curStatus
  local b = curBadges
  local p = curPomo
  local sm = curSubmap
  local r = curRec
  local needTick = isPomoRunning(p) or isRecActive(r)
  setIntervalOnce(needTick and ACTIVE_POLL_MS or IDLE_POLL_MS)
  if lastLocked then
    return
  end

  local submapActive = sm ~= ""
  local recActive = isRecActive(r)
  local recElapsed = 0
  if recActive then
    local startEpoch = math.floor(tonumber(r.startEpoch) or 0)
    if startEpoch > 0 then
      recElapsed = math.max(0, nowEpochSec() - startEpoch)
    end
  end

  local gaming = s.gaming == true
  local dnd = s.dnd == true
  local caffeine = s.caffeine == true
  local eco = s.eco == true
  local lowhz = s.lowhz == true
  local power = s.power
  local pomoActive = p.active == true
  local pomoPaused = p.paused == true
  local pomoAwaiting = p.awaitingConfirm == true
  local pomoPhase = normalizePhase(p.phase)
  local pomoRound = clampRound(p.round)
  local pomoRem = pomoActive and math.max(0, math.floor(tonumber(p.remainingSec) or 0)) or 0
  local term = b.term == true
  local notes = b.notes == true
  local pin = tonumber(b.pin) or 0
  local pip = b.pip == true
  local scratch = tonumber(b.scratch) or 0
  local powerTag = (power == "performance" and "P") or (power == "power-saver" and "S") or "B"

  if not (submapActive or recActive or gaming or dnd or caffeine or eco or lowhz or powerTag ~= "B" or pomoActive or term or notes or pin > 0 or pip or scratch > 0) then
    if lastVisible ~= false then
      lastVisible = false
      lastSig = "hidden"
      barWidget.setVisible(false)
    end
    return
  end

  local pomoStateTag = pomoActive and ((pomoAwaiting and "A") or (pomoPaused and "P") or "R") or "0"
  local sig = sm
    .. "|" .. (recActive and ("R" .. tostring(recElapsed)) or "0")
    .. "|" .. (gaming and "1" or "0")
    .. (dnd and "1" or "0")
    .. (caffeine and "1" or "0")
    .. (eco and "1" or "0")
    .. (lowhz and "1" or "0")
    .. powerTag
    .. "|" .. pomoStateTag .. ":" .. pomoPhase .. ":" .. tostring(pomoRound) .. ":" .. tostring(pomoRem)
    .. "|" .. (term and "1" or "0")
    .. "|" .. (notes and "1" or "0")
    .. "|" .. tostring(pin)
    .. "|" .. (pip and "1" or "0")
    .. "|" .. tostring(scratch)
  if lastVisible == true and sig == lastSig then
    return
  end
  lastSig = sig

  local groups = {}

  if submapActive then
    table.insert(groups, ui.row({ gap = 5, align = "center", onClick = "onSubmapClicked" }, {
      ui.glyph({ name = "keyboard", size = 14, color = "tertiary" }),
      ui.label({
        text = sm,
        fontSize = 11,
        fontWeight = "semibold",
        color = "tertiary",
      }),
    }))
  end

  if recActive then
    table.insert(groups, ui.row({ gap = 5, align = "center", onClick = "onRecClicked" }, {
      ui.glyph({ name = "circle-dot", size = 14, color = "error" }),
      ui.label({
        text = "REC " .. common.formatDuration(recElapsed),
        fontSize = 11,
        fontWeight = "semibold",
        fontFamily = "JetBrainsMono Nerd Font Propo",
        color = "error",
      }),
    }))
  end

  local modeItems = {}
  if gaming then
    table.insert(modeItems, ui.glyph({ name = "device-gamepad-2", size = 15, color = "primary" }))
  end
  if dnd then
    table.insert(modeItems, ui.glyph({ name = "bell-off", size = 15, color = "error" }))
  end
  if caffeine then
    table.insert(modeItems, ui.glyph({ name = "coffee", size = 15, color = "tertiary" }))
  end
  if eco then
    table.insert(modeItems, ui.row({ gap = 4, align = "center" }, {
      ui.glyph({ name = "leaf", size = 14, color = "secondary" }),
      ui.label({
        text = lowhz and "Eco · 48Hz" or "Eco",
        fontSize = 11,
        fontWeight = "semibold",
        color = "secondary",
      }),
    }))
  elseif lowhz then
    table.insert(modeItems, ui.row({ gap = 4, align = "center" }, {
      ui.glyph({ name = "leaf", size = 14, color = "secondary" }),
      ui.label({ text = "48Hz", fontSize = 11, fontWeight = "semibold", color = "secondary" }),
    }))
  end
  if powerTag == "P" then
    table.insert(modeItems, ui.glyph({ name = "flame", size = 15, color = "error" }))
  elseif powerTag == "S" then
    table.insert(modeItems, ui.glyph({ name = "battery-eco", size = 15, color = "secondary" }))
  end

  if #modeItems > 0 then
    table.insert(groups, ui.row({ gap = 8, align = "center", onClick = "onQuickHubClicked" }, modeItems))
  end

  if pomoActive then
    local timeStr = common.formatDuration(pomoRem)
    local color
    local glyph
    local text
    local fontFamily = "JetBrainsMono Nerd Font Propo"
    if pomoAwaiting then
      color = "tertiary"
      glyph = "player-play"
      text = "Focus " .. tostring(pomoRound) .. "/" .. tostring(POMO_ROUNDS)
      fontFamily = "Adwaita Sans"
    elseif pomoPaused then
      color = "on_surface/0.55"
      glyph = "player-pause"
      if pomoPhase == "short_break" then
        text = "Break · " .. timeStr
      elseif pomoPhase == "long_break" then
        text = "Long Break · " .. timeStr
      else
        text = tostring(pomoRound) .. "/" .. tostring(POMO_ROUNDS) .. " · " .. timeStr
      end
    elseif pomoPhase == "short_break" then
      color = "secondary"
      glyph = "coffee"
      text = "Break · " .. timeStr
    elseif pomoPhase == "long_break" then
      color = "tertiary"
      glyph = "mug"
      text = "Long Break · " .. timeStr
    else
      color = "primary"
      glyph = "clock"
      text = tostring(pomoRound) .. "/" .. tostring(POMO_ROUNDS) .. " · " .. timeStr
    end
    table.insert(groups, ui.row({ gap = 5, align = "center", onClick = "onPomoClicked" }, {
      ui.glyph({ name = glyph, size = 14, color = color }),
      ui.label({
        text = text,
        fontSize = 11,
        fontWeight = "semibold",
        fontFamily = fontFamily,
        color = color,
      }),
    }))
  end

  if term then
    table.insert(groups, ui.row({ gap = 4, align = "center", onClick = "onTermClicked" }, {
      ui.glyph({ name = "terminal", size = 15, color = "primary" }),
    }))
  end

  if notes then
    table.insert(groups, ui.row({ gap = 4, align = "center", onClick = "onNotesClicked" }, {
      ui.glyph({ name = "notes", size = 15, color = "tertiary" }),
    }))
  end

  if pin > 0 then
    local pinChildren = {
      ui.glyph({ name = "pin", size = 15, color = "primary" }),
    }
    if pin > 1 then
      pinChildren[2] = ui.label({
        text = tostring(pin),
        fontSize = 11,
        fontWeight = "semibold",
        color = "primary",
      })
    end
    table.insert(groups, ui.row({ gap = 4, align = "center", onClick = "onPinClicked" }, pinChildren))
  end

  if pip then
    table.insert(groups, ui.row({ gap = 4, align = "center", onClick = "onPipClicked" }, {
      ui.glyph({ name = "picture-in-picture", size = 15, color = "primary" }),
    }))
  end

  if scratch > 0 then
    local scratchChildren = {
      ui.glyph({ name = "stack-2", size = 15, color = "secondary" }),
    }
    if scratch > 1 then
      scratchChildren[2] = ui.label({
        text = tostring(scratch),
        fontSize = 11,
        fontWeight = "semibold",
        color = "secondary",
      })
    end
    table.insert(groups, ui.row({ gap = 4, align = "center", onClick = "onScratchpadClicked" }, scratchChildren))
  end

  local rowChildren = groups
  if #groups > 1 then
    rowChildren = {}
    for i = 1, #groups do
      if i > 1 then
        table.insert(rowChildren, ui.row({ width = 1, height = 12, radius = 999, fill = "on_surface/0.18" }, {}))
      end
      table.insert(rowChildren, groups[i])
    end
  end

  if lastVisible ~= true then
    lastVisible = true
    barWidget.setVisible(true)
  end
  barWidget.render(ui.row({ gap = 8, align = "center" }, rowChildren))
end

local function parsePayload(raw)
  if type(raw) ~= "string" or raw == "" then
    return nil
  end
  local nextState = {
    gaming = false,
    dnd = false,
    caffeine = false,
    lowhz = false,
    eco = false,
    power = "balanced",
  }
  local any = false
  for entry in string.gmatch(raw, "[^,]+") do
    local k, v = string.match(entry, "^([^=]+)=([^=]+)$")
    if k == "gaming" or k == "dnd" or k == "caffeine" or k == "lowhz" or k == "eco" then
      nextState[k] = (v == "1" or v == "true" or v == "on")
      any = true
    elseif k == "power" then
      nextState.power = v
      any = true
    end
  end
  return any and nextState or nil
end

local function parseBadges(raw)
  if type(raw) ~= "string" or raw == "" then
    return nil
  end
  local nextBadges = {
    scratch = 0,
    term = false,
    notes = false,
    pin = 0,
    pip = false,
  }
  local any = false
  for entry in string.gmatch(raw, "[^,]+") do
    local k, v = string.match(entry, "^([^=]+)=([^=]+)$")
    if k == "scratch" then
      nextBadges.scratch = math.max(0, math.floor(tonumber(v) or 0))
      any = true
    elseif k == "term" then
      nextBadges.term = (v == "1" or v == "true" or v == "on")
      any = true
    elseif k == "notes" then
      nextBadges.notes = (v == "1" or v == "true" or v == "on")
      any = true
    elseif k == "pin" then
      nextBadges.pin = math.max(0, math.floor(tonumber(v) or 0))
      any = true
    elseif k == "pip" then
      nextBadges.pip = (v == "1" or v == "true" or v == "on")
      any = true
    end
  end
  return any and nextBadges or nil
end

local function statesEqual(a, b)
  return (a.gaming == true) == (b.gaming == true)
    and (a.dnd == true) == (b.dnd == true)
    and (a.caffeine == true) == (b.caffeine == true)
    and (a.lowhz == true) == (b.lowhz == true)
    and (a.eco == true) == (b.eco == true)
    and (a.power or "balanced") == (b.power or "balanced")
end

local function badgesEqual(a, b)
  return (tonumber(a.scratch) or 0) == (tonumber(b.scratch) or 0)
    and (a.term == true) == (b.term == true)
    and (a.notes == true) == (b.notes == true)
    and (tonumber(a.pin) or 0) == (tonumber(b.pin) or 0)
    and (a.pip == true) == (b.pip == true)
end

local function handlePomoIpc(cmd)
  if type(cmd) ~= "string" or cmd == "" then
    return
  end
  if cmd == "toggle" then
    togglePomo(true)
  elseif cmd == "skip" then
    skipPomo(true)
  elseif cmd == "reset" then
    resetPomo(true)
  elseif cmd == "start" then
    startPomo(DEFAULT_POMO_MINS, true)
  elseif string.sub(cmd, 1, 6) == "start:" then
    startPomo(string.sub(cmd, 7), true)
  end
end

local function handleRecIpc(cmd)
  if type(cmd) ~= "string" or cmd == "" then
    return
  end
  local cur = getRec()
  if cmd == "stop" then
    if cur.active == true then
      noctalia.state.set("deskclock.rec", {
        active = false,
        startEpoch = 0,
        updatedAtMs = noctalia.nowMs(),
      })
    end
    return
  end
  if cmd == "start" or string.sub(cmd, 1, 6) == "start:" then
    local rawEpoch = (cmd == "start") and "" or string.sub(cmd, 7)
    local epoch = tonumber(rawEpoch)
    if not epoch or epoch <= 0 then
      epoch = nowEpochSec()
    else
      epoch = math.floor(epoch)
    end
    if cur.active ~= true or math.floor(tonumber(cur.startEpoch) or 0) ~= epoch then
      noctalia.state.set("deskclock.rec", {
        active = true,
        startEpoch = epoch,
        updatedAtMs = noctalia.nowMs(),
      })
    end
  end
end

function update()
  local p = getPomo()
  local r = getRec()
  local pomoRunning = isPomoRunning(p)
  local recRunning = isRecActive(r)

  if not pomoRunning and not recRunning then
    setIntervalOnce(IDLE_POLL_MS)
    return
  end

  if pomoRunning then
    local now = noctalia.nowMs()
    local phase = normalizePhase(p.phase)
    local round = clampRound(p.round)
    local completed = math.max(0, math.floor(tonumber(p.completedFocus) or 0))
    local focusMins = parseDurationMins(p.focusMins)
    local endAt = tonumber(p.endAtMs)
    if not endAt then
      local rem = math.max(0, math.floor(tonumber(p.remainingSec) or 0))
      endAt = now + rem * 1000
      setPomo({
        active = true,
        paused = false,
        awaitingConfirm = false,
        phase = phase,
        round = round,
        completedFocus = completed,
        focusMins = focusMins,
        remainingSec = rem,
        label = p.label or phaseLabel(phase, round),
        endAtMs = endAt,
        managedDnd = (p.managedDnd == true),
        updatedAtMs = now,
      }, false)
    else
      local remMs = endAt - now
      if remMs <= 0 then
        local lastDone = tonumber(noctalia.state.get("deskclock.pomoDoneEndAt")) or 0
        if lastDone ~= endAt then
          noctalia.state.set("deskclock.pomoDoneEndAt", endAt)
          if phase == "focus" then
            transitionFromFocus(p, now, true)
          else
            transitionFromBreak(p, now, true)
          end
        end
      else
        local remSec = math.ceil(remMs / 1000)
        if remSec ~= (tonumber(p.remainingSec) or -1) then
          setPomo({
            active = true,
            paused = false,
            awaitingConfirm = false,
            phase = phase,
            round = round,
            completedFocus = completed,
            focusMins = focusMins,
            remainingSec = remSec,
            label = p.label or phaseLabel(phase, round),
            endAtMs = endAt,
            managedDnd = (p.managedDnd == true),
            updatedAtMs = now,
          }, false)
        end
      end
    end
  end

  if recRunning and not lastLocked then
    render()
  end
end

function onIpc(event, payload)
  local raw = nil
  if type(event) == "string" then
    if string.sub(event, 1, 5) == "pomo:" or (event == "pomo" and type(payload) == "string") then
      local pomoCmd = (event == "pomo") and payload or string.sub(event, 6)
      handlePomoIpc(pomoCmd)
      return
    elseif string.sub(event, 1, 7) == "submap:" or event == "submap" then
      local rawSubmap = (event == "submap") and (type(payload) == "string" and payload or "") or string.sub(event, 8)
      local nextSubmap = noctalia.string.trim(rawSubmap)
      if nextSubmap ~= getSubmap() then
        noctalia.state.set("deskclock.submap", nextSubmap)
      end
      return
    elseif string.sub(event, 1, 4) == "rec:" or (event == "rec" and type(payload) == "string") then
      local recCmd = (event == "rec") and payload or string.sub(event, 5)
      handleRecIpc(recCmd)
      return
    elseif string.sub(event, 1, 7) == "badges:" or (event == "badges" and type(payload) == "string") then
      local badgeRaw = (event == "badges") and payload or string.sub(event, 8)
      if badgeRaw == lastBadgesRaw then
        return
      end
      local nextBadges = parseBadges(badgeRaw)
      if nextBadges then
        lastBadgesRaw = badgeRaw
        if not badgesEqual(getBadges(), nextBadges) then
          noctalia.state.set("deskclock.badges", nextBadges)
        end
      end
      return
    elseif string.sub(event, 1, 4) == "set:" then
      raw = string.sub(event, 5)
    elseif event == "set" and type(payload) == "string" then
      raw = payload
    elseif event == "dump" then
      noctalia.log("deskclock.status: " .. (noctalia.json.encode(getState()) or "?")
        .. " badges: " .. (noctalia.json.encode(getBadges()) or "?")
        .. " pomo: " .. (noctalia.json.encode(getPomo()) or "?")
        .. " submap: " .. getSubmap()
        .. " rec: " .. (noctalia.json.encode(getRec()) or "?"))
      return
    end
  end
  if raw == nil or raw == lastStatusRaw then
    return
  end
  local nextState = parsePayload(raw)
  if nextState then
    lastStatusRaw = raw
    if not statesEqual(getState(), nextState) then
      noctalia.state.set("deskclock.status", nextState)
    end
  end
end

function onSubmapClicked()
  noctalia.runAsync({
    "hyprctl",
    "eval",
    'local m = package.loaded["config.workflows"] or require("config.workflows"); if m and m.exit_submap then m.exit_submap() end',
  })
end

function onRecClicked()
  noctalia.runAsync({ "sh", "-c", '"$HOME/.config/hypr/scripts/record-screen.sh" --stop' })
end

function onQuickHubClicked()
  noctalia.runAsync({ "sh", "-c", '"$HOME/.config/hypr/scripts/quick-hub.sh"' })
end

function onPomoClicked()
  togglePomo(false)
end

function onTermClicked()
  noctalia.runAsync({ "hyprctl", "eval", 'require("config.workflows").toggle_dropterm()' })
end

function onNotesClicked()
  noctalia.runAsync({ "hyprctl", "eval", 'require("config.workflows").toggle_notes()' })
end

function onPinClicked()
  noctalia.runAsync({ "hyprctl", "eval", 'require("config.workflows").focus_or_unpin_pinned()' })
end

function onPipClicked()
  noctalia.runAsync({ "hyprctl", "eval", 'local m = package.loaded["config.autopip"]; if m and m.restore then m.restore() end' })
end

function onScratchpadClicked()
  noctalia.runAsync({ "hyprctl", "dispatch", "togglespecialworkspace" })
end

noctalia.state.watch("deskclock.status", function(value)
  curStatus = type(value) == "table" and value or EMPTY
  render()
end)

noctalia.state.watch("deskclock.badges", function(value)
  curBadges = type(value) == "table" and value or EMPTY
  render()
end)

noctalia.state.watch("deskclock.pomo", function(value)
  curPomo = type(value) == "table" and value or EMPTY
  render()
end)

noctalia.state.watch("deskclock.submap", function(value)
  curSubmap = type(value) == "string" and value or ""
  render()
end)

noctalia.state.watch("deskclock.rec", function(value)
  curRec = type(value) == "table" and value or EMPTY
  render()
end)

noctalia.state.watch("deskclock.locked", function(value)
  local locked = value == true
  if locked ~= lastLocked then
    lastLocked = locked
    if not locked then
      render()
    end
  end
end)

render()
noctalia.runAsync({ "sh", "-c", '"$HOME/.config/noctalia/hooks/sync-status.sh" --force' })
noctalia.runAsync({
  "hyprctl",
  "eval",
  'local m = package.loaded["config.deskclock"]; if m and m.sync_badges then m.sync_badges(true) end',
})
noctalia.runAsync({
  "sh",
  "-c",
  'f="${XDG_RUNTIME_DIR:-/tmp}/tonal-recording.state"; [ -r "$f" ] || exit 0; { IFS= read -r pid; IFS= read -r epoch; } < "$f"; case "$pid" in ""|*[!0-9]*) exit 0 ;; esac; [ -d "/proc/$pid" ] || exit 0; case "$epoch" in ""|*[!0-9]*) epoch="$(date +%s)" ;; esac; printf "%s\\n" "$epoch"',
}, function(res)
  local epoch = tonumber(noctalia.string.trim(res and res.stdout or ""))
  local cur = getRec()
  if epoch and epoch > 0 then
    local startEpoch = math.floor(epoch)
    if cur.active ~= true or math.floor(tonumber(cur.startEpoch) or 0) ~= startEpoch then
      noctalia.state.set("deskclock.rec", {
        active = true,
        startEpoch = startEpoch,
        updatedAtMs = noctalia.nowMs(),
      })
    end
  elseif cur.active == true and (tonumber(cur.updatedAtMs) or 0) == startupRecUpdatedAtMs then
    noctalia.state.set("deskclock.rec", {
      active = false,
      startEpoch = 0,
      updatedAtMs = noctalia.nowMs(),
    })
  end
end)
