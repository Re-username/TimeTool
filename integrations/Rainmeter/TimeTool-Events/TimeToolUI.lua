-- TimeTool-Events UI controller (ASCII only; Russian strings come from skin variables)
-- Layout v2.1: 320px panel, larger small text, 42px rows, marquee for long event names.
-- Update=40ms (25 fps) is used only for smooth marquee; data/UI logic runs once per second.
local ROWS = 16
local PORTS = {47777, 47778, 47779, 47780, 47781, 47782, 47783, 47784, 47785, 47786}
local TICKS_PER_SEC = 25
local DATA_TICKS = 25
local LIST_Y = 133
local LIST_EMPTY_H = 60
local ROW0 = 155
local ROW_H = 42
local BAR_MAX = 284

-- marquee geometry (must match default.ini and cyberpunk.ini)
local HERO_NAME_W = 284
local HERO_FONT_PT = 18
local HERO_SPEED = 56
local ROW_NAME_W = 190
local ROW_FONT_PT = 9.5
local ROW_SPEED = 40
local CHAR_ADVANCE_PER_PT = 0.7333  -- Consolas advance 0.55em * 96/72
local MARQ_START_TICKS = 20         -- 0.8s pause at the start of the text (each loop)
local MARQ_SEP = '   //   '  -- ASCII separator between looped copies (Lua strings are ANSI in Rainmeter)

local PALETTES = {
  default = {
    advance = 0.70,
    empty   = { fill = '43,46,51,245', stroke = '60,64,71,255', bar = '112,118,128', value = '160,165,174', tag = '135,141,151', sub = '135,141,151' },
    offline = { fill = '43,46,51,245', stroke = '60,64,71,255', bar = '112,118,128', value = '160,165,174', tag = '135,141,151', sub = '135,141,151' },
    event   = { fill = '44,52,68,245', stroke = '82,100,132,255', bar = '138,180,248', value = '230,232,236', tag = '138,180,248', sub = '160,165,174' },
    timer   = { fill = '44,52,68,245', stroke = '82,100,132,255', bar = '138,180,248', value = '230,232,236', tag = '138,180,248', sub = '160,165,174' },
    pause   = { fill = '59,51,38,245', stroke = '110,91,60,255', bar = '229,181,103', value = '230,232,236', tag = '229,181,103', sub = '160,165,174' },
    done    = { fill = '41,56,45,245', stroke = '70,96,74,255', bar = '143,209,139', value = '230,232,236', tag = '143,209,139', sub = '160,165,174' },
  },
  light = {
    advance = 0.70,
    empty   = { fill = '246,247,249,245', stroke = '214,218,224,255', bar = '160,170,182', value = '90,100,115',  tag = '107,114,128', sub = '120,130,145' },
    offline = { fill = '246,247,249,245', stroke = '214,218,224,255', bar = '160,170,182', value = '90,100,115',  tag = '107,114,128', sub = '120,130,145' },
    event   = { fill = '238,244,255,245', stroke = '205,216,240,255', bar = '62,95,215',   value = '31,41,55',   tag = '76,110,245',  sub = '90,100,115' },
    timer   = { fill = '238,244,255,245', stroke = '205,216,240,255', bar = '62,95,215',   value = '31,41,55',   tag = '76,110,245',  sub = '90,100,115' },
    pause   = { fill = '255,247,232,245', stroke = '236,214,178,255', bar = '175,110,10',  value = '31,41,55',   tag = '160,100,10',  sub = '90,100,115' },
    done    = { fill = '238,250,242,245', stroke = '196,226,206,255', bar = '32,135,75',   value = '31,41,55',   tag = '30,120,60',   sub = '90,100,115' },
  },
  old = {
    advance = 0.7333,
    empty   = { fill = '13,19,26,236',  stroke = '34,48,62,255',   bar = '70,90,105',  value = '125,145,160', tag = '122,150,172', sub = '150,175,195' },
    offline = { fill = '13,19,26,236',  stroke = '34,48,62,255',   bar = '70,90,105',  value = '125,145,160', tag = '122,150,172', sub = '150,175,195' },
    event   = { fill = '18,35,63,236',  stroke = '46,120,255,200', bar = '46,120,255', value = '235,243,250', tag = '122,150,172', sub = '150,175,195' },
    timer   = { fill = '18,48,63,236',  stroke = '44,201,255,200', bar = '44,201,255', value = '235,243,250', tag = '122,150,172', sub = '150,175,195' },
    pause   = { fill = '52,43,22,236',  stroke = '255,170,0,200',  bar = '255,170,0',  value = '235,243,250', tag = '122,150,172', sub = '150,175,195' },
    done    = { fill = '18,48,63,236',  stroke = '44,201,255,200', bar = '44,201,255', value = '235,243,250', tag = '122,150,172', sub = '150,175,195' },
  },
  cyberpunk = {
    advance = 0.7333,
    empty   = { fill = '22,22,22,245', stroke = '42,42,42,255',    bar = '42,42,42',    value = '138,138,138', tag = '138,138,138', sub = '138,138,138' },
    offline = { fill = '22,22,22,245', stroke = '42,42,42,255',    bar = '42,42,42',    value = '138,138,138', tag = '138,138,138', sub = '138,138,138' },
    event   = { fill = '31,31,31,245', stroke = '44,201,255,230',  bar = '44,201,255',  value = '214,214,214', tag = '44,201,255',  sub = '160,160,160' },
    timer   = { fill = '31,31,31,245', stroke = '44,201,255,230',  bar = '44,201,255',  value = '44,201,255',  tag = '44,201,255',  sub = '160,160,160' },
    pause   = { fill = '31,31,31,245', stroke = '255,46,166,230',  bar = '255,46,166',  value = '255,46,166',  tag = '255,46,166',  sub = '160,160,160' },
    done    = { fill = '31,31,31,245', stroke = '168,255,62,230',  bar = '168,255,62',  value = '168,255,62',  tag = '168,255,62',  sub = '160,160,160' },
  },
}

local visible = {}
local marquee = {}
local frame = 0
local dirty = false
local heroText = ''
local rowText = {}
local showCount = 0
local activePalette = PALETTES.default
local lastH = nil
local lastListH = nil
local lastBarW = -1
local lastOffline = nil
local lastTheme = nil
local currentEventPort = 47777
local finishedSince = nil
local probeEnabled = {}
local lastScanTrigger = 0
local scanPending = false
-- cyberpunk FX
local FX_EVERY_TICKS = 4
local activeFx = false
local fxTick = 0
local fxNoiseFlip = false
local fxNextGlitchFrame = 0
local fxGlitchUntil = 0
local fxGlitchStep = 0
local curPanelH = 203
local lastBgPath = nil
local lastListPath = nil

local function trim(s)
  if not s then return '' end
  return (s:gsub('^%s+', ''):gsub('%s+$', ''))
end

local function ms(name)
  local m = SKIN:GetMeasure(name)
  if not m then return '' end
  local s = m:GetStringValue()
  if not s then return '' end
  return s
end

local function setopt(meter, opt, val)
  SKIN:Bang('!SetOption', meter, opt, val)
end

local function setvar(name, val)
  SKIN:Bang('!SetVariable', name, val)
end

local function stripBom(s)
  s = s:gsub('^\239\187\191', '')
  s = s:gsub('^%?+', '')
  return s
end

local function utf8len(s)
  local n = 0
  for i = 1, #s do
    local b = string.byte(s, i)
    if b < 128 or b >= 192 then n = n + 1 end
  end
  return n
end

local function splitEvents(raw)
  local list = {}
  raw = raw or ''
  raw = stripBom(raw)
  raw = raw:gsub('\r\n', '\n'):gsub('\r', '\n')
  for line in (raw .. '\n'):gmatch('(.-)\n') do
    line = trim(line)
    if line ~= '' then
      local a, b, c = line:match('^([^|]*)|([^|]*)|(.*)$')
      if a and a ~= '' then
        list[#list + 1] = { name = trim(a), date = trim(b or ''), left = trim(c or '') }
      end
    end
  end
  return list
end

local function clamp01(x)
  if not x or x ~= x then return 0 end
  if x < 0 then return 0 end
  if x > 1 then return 1 end
  return x
end

local function hmsToSeconds(s)
  if not s then return nil end
  local h, m, sec = s:match('^(%d+):(%d+):(%d+)$')
  if not h then return nil end
  return tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(sec)
end

local function probeJson(port)
  if SKIN:GetVariable('POK' .. port) ~= '1' then return nil end
  local raw = trim(ms('MeasureProbe' .. port))
  if raw == '' then return nil end
  raw = stripBom(raw)
  if not raw:find('IsRunning', 1, true) then return nil end
  return raw
end

local function parseLivePorts(text)
  local live = {}
  text = text or ''
  for line in (text .. '\n'):gmatch('(.-)\n') do
    if line:find('LISTENING', 1, true) then
      local port = tonumber(line:match('127%.0%.0%.1:(%d+)'))
      if port and port >= 47777 and port <= 47786 then live[port] = true end
    end
  end
  return live
end

local function daysInMonth(y, m)
  if m == 2 then
    if (y % 4 == 0 and y % 100 ~= 0) or (y % 400 == 0) then return 29 end
    return 28
  end
  if m == 4 or m == 6 or m == 9 or m == 11 then return 30 end
  return 31
end

local function applyShift(epoch, mode)
  if not epoch or not mode or mode == 'none' then return epoch end
  local w = os.date('*t', epoch).wday -- 1 = Sunday, 7 = Saturday
  if mode == 'friday' then
    if w == 7 then return epoch - 86400 end
    if w == 1 then return epoch - 2 * 86400 end
  elseif mode == 'monday' then
    if w == 7 then return epoch + 2 * 86400 end
    if w == 1 then return epoch + 86400 end
  end
  return epoch
end

-- progress for the nearest event: time left / full interval between occurrences
local function eventProgress()
  local ej = stripBom(ms('MeasureEventsJson'))
  if ej == '' then return 0 end
  local first = ej:match('^%s*%[%s*(%b{})')
  if not first then return 0 end
  local nextStr = first:match('"Next":"([^"]+)"')
  if not nextStr then return 0 end
  local d, mo, y, h, mi = nextStr:match('^(%d%d)%.(%d%d)%.(%d%d%d%d)%s+(%d%d):(%d%d)')
  if not d then return 0 end
  local nextEpoch = os.time({ year = tonumber(y), month = tonumber(mo), day = tonumber(d), hour = tonumber(h), min = tonumber(mi), sec = 0 })
  if not nextEpoch then return 0 end
  local left = nextEpoch - os.time()
  if left < 0 then left = 0 end
  local repeatMode = first:match('"Repeat":"([^"]+)"') or 'none'
  local shift = first:match('"WeekendShift":"([^"]+)"') or 'none'
  local total = 0
  if repeatMode == 'daily' then
    total = 86400
  elseif repeatMode == 'weekly' then
    total = 7 * 86400
  elseif repeatMode == 'monthly' or repeatMode == 'yearly' then
    local tp = os.date('*t', nextEpoch)
    local py, pm, pd = tp.year, tp.month, tp.day
    if repeatMode == 'monthly' then
      pm = pm - 1
      if pm == 0 then pm = 12; py = py - 1 end
    else
      py = py - 1
    end
    local maxd = daysInMonth(py, pm)
    if pd > maxd then pd = maxd end
    local prevEpoch = os.time({ year = py, month = pm, day = pd, hour = tp.hour, min = tp.min, sec = 0 })
    if prevEpoch then
      prevEpoch = applyShift(prevEpoch, shift)
      total = nextEpoch - prevEpoch
    end
  end
  if total <= 0 then return 0 end
  return clamp01(left / total)
end

local function hideRow(i)
  setopt('MeterEventClip' .. i, 'Hidden', '1')
  setopt('MeterEvent' .. i, 'Hidden', '1')
  setopt('MeterDate' .. i, 'Hidden', '1')
  setopt('MeterLeft' .. i, 'Hidden', '1')
  setopt('MeterSep' .. i, 'Hidden', '1')
  setopt('MeterEvent' .. i, 'X', '0')
  -- move hidden meters inside the panel so DynamicWindowSize does not grow to them
  setopt('MeterEventClip' .. i, 'Y', '8')
  setopt('MeterDate' .. i, 'Y', '8')
  setopt('MeterLeft' .. i, 'Y', '8')
  setopt('MeterSep' .. i, 'Y', '8')
  marquee['row' .. i] = nil
  rowText[i] = nil
end

local function showRow(i)
  local base = ROW0 + (i - 1) * ROW_H
  setopt('MeterEventClip' .. i, 'Y', tostring(base + 1))
  setopt('MeterDate' .. i, 'Y', tostring(base + 3))
  setopt('MeterLeft' .. i, 'Y', tostring(base + 22))
  setopt('MeterSep' .. i, 'Y', tostring(base + 38))
  setopt('MeterEventClip' .. i, 'Hidden', '0')
  setopt('MeterEvent' .. i, 'Hidden', '0')
  setopt('MeterDate' .. i, 'Hidden', '0')
  setopt('MeterLeft' .. i, 'Hidden', '0')
  setopt('MeterSep' .. i, 'Hidden', '0')
end

local function applyTheme(key)
  if lastTheme == key then return end
  lastTheme = key
  local t = activePalette[key] or activePalette.empty
  setvar('HeroFill', t.fill)
  setvar('HeroStroke', t.stroke)
  setvar('BarColor', t.bar)
  setvar('HeroValueColor', t.value)
  setvar('HeroTagColor', t.tag)
  setvar('HeroSubColor', t.sub)
end

local function toggleProbes(live)
  for _, port in ipairs(PORTS) do
    local want = live[port] == true
    if want and not probeEnabled[port] then
      probeEnabled[port] = true
      setvar('POK' .. port, '0')
      setopt('MeasureProbe' .. port, 'UpdateRate', tostring(TICKS_PER_SEC))
      setopt('MeasureProbe' .. port, 'Disabled', '0')
      SKIN:Bang('!UpdateMeasure', 'MeasureProbe' .. port)
    elseif (not want) and probeEnabled[port] then
      probeEnabled[port] = false
      setopt('MeasureProbe' .. port, 'UpdateRate', '0')
      setopt('MeasureProbe' .. port, 'Disabled', '1')
      setvar('POK' .. port, '0')
    end
  end
end

-- Marquee "cylinder": the text is repeated with a separator and scrolls left.
-- One full period later the copy at offset 0 looks exactly like the original start, so the
-- loop is seamless (no teleport); it pauses at the beginning of the text, then scrolls again.
-- Returns x offset (<= 0), display text, and whether any option needs to be applied.
local function marqueeState(key, text, availW, fontPt, speedPx)
  local st = marquee[key]
  local adv = (activePalette and activePalette.advance) or CHAR_ADVANCE_PER_PT
  local textW = utf8len(text) * fontPt * adv
  local overflow = textW - availW
  if overflow <= 1 then
    if (not st) or st.text ~= text or st.mode ~= 'static' then
      marquee[key] = { text = text, mode = 'static', phase = 'static', t = 0, offset = 0, x = 0, display = text }
      return 0, text, true
    end
    return 0, text, false
  end
  local sepW = utf8len(MARQ_SEP) * fontPt * adv
  local period = textW + sepW
  local display = text .. MARQ_SEP .. text
  if (not st) or st.text ~= text or st.mode == 'static' then
    marquee[key] = { text = text, mode = 'scroll', phase = 'start', t = 0, offset = 0, x = 0, period = period, display = display }
    return 0, display, true
  end
  if st.phase == 'start' then
    st.t = st.t + 1
    st.offset = 0
    if st.t >= MARQ_START_TICKS then st.phase = 'scroll'; st.t = 0 end
  else
    st.offset = st.offset - speedPx / TICKS_PER_SEC
    if st.offset <= -st.period then
      -- the looped copy is now exactly at the starting position: pause here, no visual jump
      st.offset = 0
      st.phase = 'start'
      st.t = 0
    end
  end
  local x = math.floor(st.offset + 0.5)
  if x > 0 then x = 0 end
  local changed = (x ~= st.x) or (st.display ~= display)
  st.x = x
  st.display = display
  return x, display, changed
end

local function applyMeterMarquee(key, meter, text, availW, fontPt, speedPx)
  local x, display, changed = marqueeState(key, text, availW, fontPt, speedPx)
  if changed then
    setopt(meter, 'Text', display)
    setopt(meter, 'X', tostring(x))
    return true
  end
  return false
end

local function applyAllMarquee()
  local changed = false
  if applyMeterMarquee('hero', 'MeterHero', heroText, HERO_NAME_W, HERO_FONT_PT, HERO_SPEED) then
    changed = true
  end
  for i = 1, showCount do
    if visible[i] == true then
      local text = rowText[i] or ''
      if applyMeterMarquee('row' .. i, 'MeterEvent' .. i, text, ROW_NAME_W, ROW_FONT_PT, ROW_SPEED) then
        changed = true
      end
    end
  end
  return changed
end

local function updateCyberPaths(listH, h)
  if not activeFx then return end
  local bg = '12,0 | LineTo 308,0 | LineTo 320,12 | LineTo 320,' .. (h - 12) ..
    ' | LineTo 308,' .. h .. ' | LineTo 12,' .. h .. ' | LineTo 0,' .. (h - 12) .. ' | LineTo 0,12 | ClosePath 1'
  if bg ~= lastBgPath then
    setopt('MeterBackground', 'BGPath', bg)
    lastBgPath = bg
  end
  local lp = '8,0 | LineTo 292,0 | LineTo 300,8 | LineTo 300,' .. (listH - 8) ..
    ' | LineTo 292,' .. listH .. ' | LineTo 8,' .. listH .. ' | LineTo 0,' .. (listH - 8) .. ' | LineTo 0,8 | ClosePath 1'
  if lp ~= lastListPath then
    setopt('MeterListBg', 'ListPath', lp)
    lastListPath = lp
  end
end

-- Build a randomized glitch burst: 3..6 fill-only bars (no stroke), optional wide tear and white scan line.
local function spawnGlitch()
  local cols = { '44,201,255', '255,46,166', '255,255,255' }
  local top = 14
  local bottom = curPanelH - 14
  local n = math.random(3, 6)
  local wide = math.random(1, 100) <= 65
  local white = math.random(1, 100) <= 60
  for i = 1, 6 do
    local key = (i == 1) and 'Shape' or ('Shape' .. i)
    local shape
    if i > n then
      shape = 'Rectangle 0,0,0,0,0 | StrokeWidth 0'
    elseif i == 1 and white then
      local w = math.random(110, 296)
      local hh = math.random(1, 3)
      local x = math.random(4, 316 - w)
      local y = math.random(top, bottom - hh)
      shape = 'Rectangle ' .. x .. ',' .. y .. ',' .. w .. ',' .. hh .. ',0 | Fill Color 255,255,255,' .. math.random(90, 180) .. ' | StrokeWidth 0'
    elseif i == 2 and wide then
      local w = math.random(270, 310)
      local x = math.random(2, 320 - w)
      local y = math.random(top, curPanelH - 16)
      local c = cols[math.random(1, 3)]
      shape = 'Rectangle ' .. x .. ',' .. y .. ',' .. w .. ',2,0 | Fill Color ' .. c .. ',' .. math.random(80, 150) .. ' | StrokeWidth 0'
    else
      local w = math.random(24, 296)
      local hh = math.random(1, 5)
      local x = math.random(4, 316 - w)
      local y = math.random(top, bottom - hh)
      local c = cols[math.random(1, 3)]
      shape = 'Rectangle ' .. x .. ',' .. y .. ',' .. w .. ',' .. hh .. ',0 | Fill Color ' .. c .. ',' .. math.random(70, 180) .. ' | StrokeWidth 0'
    end
    setopt('fxGlitch', key, shape)
  end
end

-- Random noise flicker (not sine), plus short VHS glitch bursts refreshed every 2 frames.
local function updateFx()
  if not activeFx then return false end
  local changed = false
  if fxGlitchUntil > 0 then
    if frame >= fxGlitchUntil then
      setopt('fxGlitch', 'Hidden', '1')
      fxGlitchUntil = 0
      changed = true
    elseif frame >= fxGlitchStep then
      spawnGlitch()
      fxGlitchStep = frame + math.random(1, 3)
      changed = true
    end
  end
  fxTick = fxTick + 1
  if fxTick >= FX_EVERY_TICKS then
    fxTick = 0
    fxNoiseFlip = not fxNoiseFlip
    setopt('fxNoiseA', 'Hidden', fxNoiseFlip and '1' or '0')
    setopt('fxNoiseB', 'Hidden', fxNoiseFlip and '0' or '1')
    setopt('fxNoiseA', 'ImageTint', '255,255,255,' .. math.random(150, 245))
    setopt('fxNoiseB', 'ImageTint', '255,255,255,' .. math.random(150, 245))
    setvar('PanelBg', '0,0,0,' .. (235 + math.random(0, 6)))
    changed = true
  end
  if fxGlitchUntil == 0 and frame >= fxNextGlitchFrame then
    spawnGlitch()
    setopt('fxGlitch', 'Hidden', '0')
    fxGlitchUntil = frame + math.random(4, 12)   -- 160..480 ms burst
    fxGlitchStep = frame + math.random(1, 2)
    fxNextGlitchFrame = frame + 35 + math.random(0, 150) -- scattered next burst in ~1.4..7.4 s
    changed = true
  end
  return changed
end

local function updateData()
  local txtDash = SKIN:GetVariable('TxtDash')
  local txtOffline = SKIN:GetVariable('TxtOffline')
  local txtOfflineSub = SKIN:GetVariable('TxtOfflineSub')
  local txtOfflineHint = SKIN:GetVariable('TxtOfflineHint')
  local txtThrough = SKIN:GetVariable('TxtThrough')
  local txtNoEvents = SKIN:GetVariable('TxtNoEvents')
  local txtTimeUp = SKIN:GetVariable('TxtTimeUp')
  local txtTagNext = SKIN:GetVariable('TxtTagNext')
  local txtTagTimer = SKIN:GetVariable('TxtTagTimer')
  local txtTagOffline = SKIN:GetVariable('TxtTagOffline')
  local txtRunning = SKIN:GetVariable('TxtRunning')
  local txtPaused = SKIN:GetVariable('TxtPaused')

  -- 1) Hidden port scan via Rainmeter RunCommand (no console window).
  local now = os.time()
  if (not scanPending) and (lastScanTrigger == 0 or now - lastScanTrigger >= 3) then
    lastScanTrigger = now
    scanPending = true
    SKIN:Bang('!CommandMeasure', 'MeasureNetScan', 'Run')
  end
  if scanPending then
    local mScan = SKIN:GetMeasure('MeasureNetScan')
    local scanState = mScan and mScan:GetValue() or -1
    if scanState and scanState >= 1 then
      scanPending = false
      local text = (mScan:GetStringValue()) or ''
      toggleProbes(parseLivePorts(text))
    elseif (not scanState) or scanState < 0 then
      scanPending = false
      lastScanTrigger = 0
    elseif scanState == 0 and (os.time() - lastScanTrigger) > 5 then
      scanPending = false
    end
  end

  -- 2) Find reachable TimeTool instances among enabled probes.
  local primaryPort = nil
  local runningPort = nil
  local finishedPort = nil
  for _, port in ipairs(PORTS) do
    local raw = probeJson(port)
    if raw then
      if not primaryPort then primaryPort = port end
      local isRunning = raw:find('"IsRunning":true', 1, true) ~= nil
      local isPaused = raw:find('"IsPaused":true', 1, true) ~= nil
      local isFinished = raw:find('"Finished":true', 1, true) ~= nil
      if (isRunning or isPaused) and not runningPort then runningPort = port end
      if isFinished and not finishedPort then finishedPort = port end
    end
  end
  local offline = primaryPort == nil

  -- A finished timer is shown for 30 seconds, then the widget returns to the nearest event.
  local showTimeUp = false
  if runningPort then
    finishedSince = nil
  elseif finishedPort then
    if finishedSince == nil then finishedSince = os.time() end
    if os.time() - finishedSince < 30 then showTimeUp = true end
  else
    finishedSince = nil
  end

  if offline ~= lastOffline then
    setvar('Offline', offline and '1' or '0')
    lastOffline = offline
  end

  -- 3) Events are read from the active-timer instance if there is one, otherwise from the primary instance.
  local dataPort = runningPort or primaryPort
  if (not offline) and dataPort and dataPort ~= currentEventPort then
    setopt('MeasureEvents', 'URL', 'http://127.0.0.1:' .. dataPort .. '/events.txt')
    setopt('MeasureEventsJson', 'URL', 'http://127.0.0.1:' .. dataPort .. '/events.json')
    SKIN:Bang('!UpdateMeasure', 'MeasureEvents')
    SKIN:Bang('!UpdateMeasure', 'MeasureEventsJson')
    currentEventPort = dataPort
  end

  -- 4) Hero block and progress bar.
  local hero, sub, heroTag = txtDash, '', txtTagNext
  local themeKey = 'empty'
  local timerActive = false
  local pct = 0
  if offline then
    hero = txtOffline
    sub = txtOfflineSub
    heroTag = txtTagOffline
    themeKey = 'offline'
  elseif runningPort then
    local raw = probeJson(runningPort)
    timerActive = true
    local rem = raw and raw:match('"Remaining":"([^"]+)"')
    local totalStr = raw and raw:match('"Total":"([^"]+)"')
    local paused = raw ~= nil and raw:find('"IsPaused":true', 1, true) ~= nil
    hero = rem or txtDash
    heroTag = txtTagTimer
    sub = paused and txtPaused or txtRunning
    themeKey = paused and 'pause' or 'timer'
    local remS = hmsToSeconds(rem)
    local totalS = hmsToSeconds(totalStr)
    if remS and totalS and totalS > 0 then pct = clamp01(remS / totalS) end
  elseif showTimeUp then
    timerActive = true
    hero = txtTimeUp
    sub = ''
    heroTag = txtTagTimer
    themeKey = 'done'
    pct = 0
  end

  local ev = splitEvents(ms('MeasureEvents'))
  local count = #ev
  if count > ROWS then count = ROWS end

  if (not offline) and (not timerActive) then
    if count >= 1 then
      hero = ev[1].name
      sub = ''
      if ev[1].left ~= '' then sub = txtThrough .. ' ' .. ev[1].left end
      pct = eventProgress()
      heroTag = txtTagNext
      themeKey = 'event'
    end
  end

  applyTheme(themeKey)
  setopt('MeterHeroTag', 'Text', heroTag)
  setopt('MeterHeroSub', 'Text', sub)
  heroText = hero

  local barW = math.floor(BAR_MAX * pct + 0.5)
  if barW < 0 then barW = 0 end
  if barW > BAR_MAX then barW = BAR_MAX end
  if barW ~= lastBarW then
    setvar('BarW', tostring(barW))
    lastBarW = barW
  end

  -- 5) Event rows.
  showCount = (not offline) and count or 0
  for i = 1, ROWS do
    local show = (not offline) and (i <= count)
    if show then
      local e = ev[i]
      setopt('MeterDate' .. i, 'Text', e.date)
      setopt('MeterLeft' .. i, 'Text', txtThrough .. ' ' .. e.left)
      rowText[i] = e.name
      if visible[i] ~= true then
        showRow(i)
        visible[i] = true
      end
    elseif visible[i] ~= false then
      hideRow(i)
      visible[i] = false
    end
  end

  -- 6) Empty / offline message and list header count.
  local showEmpty = offline or count == 0
  local emptyText = offline and txtOfflineHint or txtNoEvents
  setopt('MeterEmpty', 'Text', emptyText)
  setopt('MeterEmpty', 'Hidden', showEmpty and '0' or '1')
  setopt('MeterListCount', 'Text', offline and txtDash or tostring(count))

  -- 7) Panel height: list band grows with the number of visible events.
  local listH = LIST_EMPTY_H
  if (not offline) and count > 0 then listH = 26 + ROW_H * count end
  local h = LIST_Y + listH + 10
  curPanelH = h
  if activeFx and (listH ~= lastListH or h ~= lastH) then updateCyberPaths(listH, h) end
  if listH ~= lastListH then
    setvar('ListH', tostring(listH))
    lastListH = listH
  end
  if h ~= lastH then
    setvar('PanelH', tostring(h))
    setvar('FxH', tostring(h - 24))
    lastH = h
  end
  dirty = true
end

function Initialize()
  visible = {}
  marquee = {}
  frame = 0
  dirty = false
  heroText = ''
  rowText = {}
  showCount = 0
  lastH = nil
  lastListH = nil
  lastBarW = -1
  lastOffline = nil
  lastTheme = nil
  currentEventPort = 47777
  finishedSince = nil
  probeEnabled = {}
  lastScanTrigger = 0
  scanPending = false
  local uiTheme = SKIN:GetVariable('UiTheme') or 'default'
  activePalette = PALETTES[uiTheme] or PALETTES.default
  activeFx = (uiTheme == 'cyberpunk')
  math.randomseed(os.time())
  fxTick = 0
  fxNoiseFlip = false
  fxNextGlitchFrame = 15 + math.random(0, 45)
  fxGlitchUntil = 0
  fxGlitchStep = 0
  curPanelH = 203
  lastBgPath = nil
  lastListPath = nil
end

function Update()
  frame = frame + 1
  if frame == 1 or (frame % DATA_TICKS) == 0 then
    updateData()
  end
  local marqueeChanged = applyAllMarquee()
  local fxChanged = updateFx()
  if dirty or marqueeChanged or fxChanged then
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
    dirty = false
  end
  return 0
end
