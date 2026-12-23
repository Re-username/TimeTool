-- TimeTool-Events UI controller (ASCII only; Russian strings come from skin variables)
-- Layout v2.0 "cyberdeck": 320px panel, 300px inner cards, 38px event rows, no overlapping text.
local ROWS = 16
local PORTS = {47777, 47778, 47779, 47780, 47781, 47782, 47783, 47784, 47785, 47786}
local LIST_Y = 128
local LIST_EMPTY_H = 56
local ROW0 = 148
local ROW_H = 38
local BAR_MAX = 284
local THEMES = {
  empty   = { fill = '13,19,26,236', stroke = '34,48,62,255',   bar = '70,90,105',   value = '125,145,160' },
  offline = { fill = '13,19,26,236', stroke = '34,48,62,255',   bar = '70,90,105',   value = '125,145,160' },
  event   = { fill = '18,35,63,236', stroke = '46,120,255,200', bar = '46,120,255',  value = '235,243,250' },
  timer   = { fill = '18,48,63,236', stroke = '44,201,255,200', bar = '44,201,255',  value = '235,243,250' },
  pause   = { fill = '52,43,22,236', stroke = '255,170,0,200',  bar = '255,170,0',   value = '235,243,250' },
  done    = { fill = '18,48,63,236', stroke = '44,201,255,200', bar = '44,201,255',  value = '235,243,250' },
}
local visible = {}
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

local function stripBom(s)
  s = s:gsub('^\239\187\191', '')
  s = s:gsub('^%?+', '')
  return s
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
  setopt('MeterEvent' .. i, 'Hidden', '1')
  setopt('MeterDate' .. i, 'Hidden', '1')
  setopt('MeterLeft' .. i, 'Hidden', '1')
  setopt('MeterSep' .. i, 'Hidden', '1')
  -- move hidden meters inside the panel so DynamicWindowSize does not grow to them
  setopt('MeterEvent' .. i, 'Y', '8')
  setopt('MeterDate' .. i, 'Y', '8')
  setopt('MeterLeft' .. i, 'Y', '8')
  setopt('MeterSep' .. i, 'Y', '8')
end

local function showRow(i)
  local base = ROW0 + (i - 1) * ROW_H
  setopt('MeterEvent' .. i, 'Y', tostring(base + 1))
  setopt('MeterDate' .. i, 'Y', tostring(base + 3))
  setopt('MeterLeft' .. i, 'Y', tostring(base + 19))
  setopt('MeterSep' .. i, 'Y', tostring(base + 34))
  setopt('MeterEvent' .. i, 'Hidden', '0')
  setopt('MeterDate' .. i, 'Hidden', '0')
  setopt('MeterLeft' .. i, 'Hidden', '0')
  setopt('MeterSep' .. i, 'Hidden', '0')
end

local function applyTheme(key)
  if lastTheme == key then return end
  lastTheme = key
  local t = THEMES[key] or THEMES.empty
  SKIN:Bang('!SetVariable', 'HeroFill', t.fill)
  SKIN:Bang('!SetVariable', 'HeroStroke', t.stroke)
  SKIN:Bang('!SetVariable', 'BarColor', t.bar)
  SKIN:Bang('!SetVariable', 'HeroValueColor', t.value)
end

local function toggleProbes(live)
  for _, port in ipairs(PORTS) do
    local want = live[port] == true
    if want and not probeEnabled[port] then
      probeEnabled[port] = true
      SKIN:Bang('!SetVariable', 'POK' .. port, '0')
      setopt('MeasureProbe' .. port, 'UpdateRate', '1')
      setopt('MeasureProbe' .. port, 'Disabled', '0')
      SKIN:Bang('!UpdateMeasure', 'MeasureProbe' .. port)
    elseif (not want) and probeEnabled[port] then
      probeEnabled[port] = false
      setopt('MeasureProbe' .. port, 'UpdateRate', '0')
      setopt('MeasureProbe' .. port, 'Disabled', '1')
      SKIN:Bang('!SetVariable', 'POK' .. port, '0')
    end
  end
end

function Initialize()
  visible = {}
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
end

function Update()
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
  --    Every 3 seconds check which 127.0.0.1:47777..47786 ports are listening,
  --    and enable probes only for those ports.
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
      -- command did not start (possible on the very first skin update): retry on next update
      scanPending = false
      lastScanTrigger = 0
    elseif scanState == 0 and (os.time() - lastScanTrigger) > 5 then
      -- safety timeout
      scanPending = false
    end
  end

  -- 2) Find reachable TimeTool instances among enabled probes.
  --    Prefer an instance with an active timer (running/paused), then a finished one.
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
    SKIN:Bang('!SetVariable', 'Offline', offline and '1' or '0')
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
  setopt('MeterHero', 'Text', hero)
  setopt('MeterHeroSub', 'Text', sub)

  local barW = math.floor(BAR_MAX * pct + 0.5)
  if barW < 0 then barW = 0 end
  if barW > BAR_MAX then barW = BAR_MAX end
  if barW ~= lastBarW then
    SKIN:Bang('!SetVariable', 'BarW', tostring(barW))
    lastBarW = barW
  end

  -- 5) Event rows.
  for i = 1, ROWS do
    local show = (not offline) and (i <= count)
    if show then
      local e = ev[i]
      setopt('MeterEvent' .. i, 'Text', e.name)
      setopt('MeterDate' .. i, 'Text', e.date)
      setopt('MeterLeft' .. i, 'Text', txtThrough .. ' ' .. e.left)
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
  if (not offline) and count > 0 then listH = 24 + ROW_H * count end
  local h = LIST_Y + listH + 10
  if listH ~= lastListH then
    SKIN:Bang('!SetVariable', 'ListH', tostring(listH))
    lastListH = listH
  end
  if h ~= lastH then
    SKIN:Bang('!SetVariable', 'PanelH', tostring(h))
    lastH = h
  end

  SKIN:Bang('!UpdateMeter', '*')
  SKIN:Bang('!Redraw')
  return 0
end