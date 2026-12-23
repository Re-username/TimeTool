-- TimeTool Clock cyberpunk FX: random noise flicker + short VHS glitch bursts (ASCII only)
local frame = 0
local fxTick = 0
local noiseFlip = false
local nextGlitchFrame = 0
local glitchUntil = 0
local glitchStep = 0
local PANEL_H = 193
local GLITCH_FRAMES = 2

local function setopt(meter, opt, val)
  SKIN:Bang('!SetOption', meter, opt, val)
end

-- Build 6 glitch bars: random blocks, a colored full-width tear and a bright white scan tear.
local function spawnGlitch()
  local cols = { '44,201,255', '255,46,166', '255,255,255' }
  local bottom = math.max(30, PANEL_H - 8)
  for i = 1, 6 do
    local key = (i == 1) and 'Shape' or ('Shape' .. i)
    local shape
    if i == 6 then
      local y = math.random(22, PANEL_H - 22)
      shape = 'Rectangle 12,' .. y .. ',296,2,0 | Fill Color 255,255,255,' .. math.random(100, 170)
    elseif i == 5 then
      local y = math.random(14, PANEL_H - 16)
      local c = (math.random(1, 2) == 1) and '44,201,255' or '255,46,166'
      shape = 'Rectangle 6,' .. y .. ',308,2,0 | Fill Color ' .. c .. ',' .. math.random(90, 150)
    else
      local w = math.random(40, 296)
      local hh = math.random(2, 5)
      local x = math.random(4, 316 - w)
      local y = math.random(8, bottom - hh)
      local c = cols[math.random(1, 3)]
      shape = 'Rectangle ' .. x .. ',' .. y .. ',' .. w .. ',' .. hh .. ',0 | Fill Color ' .. c .. ',' .. math.random(80, 160)
    end
    setopt('fxGlitch', key, shape)
  end
end

function Initialize()
  frame = 0
  fxTick = 0
  noiseFlip = false
  glitchUntil = 0
  glitchStep = 0
  math.randomseed(os.time())
  nextGlitchFrame = 16 + math.random(0, 20)
end

function Update()
  frame = frame + 1
  local changed = false
  if glitchUntil > 0 then
    if frame >= glitchUntil then
      setopt('fxGlitch', 'Hidden', '1')
      glitchUntil = 0
      changed = true
    elseif frame >= glitchStep then
      spawnGlitch()
      glitchStep = frame + 1
      changed = true
    end
  end
  fxTick = fxTick + 1
  if fxTick >= 2 then
    fxTick = 0
    noiseFlip = not noiseFlip
    setopt('fxNoiseA', 'Hidden', noiseFlip and '1' or '0')
    setopt('fxNoiseB', 'Hidden', noiseFlip and '0' or '1')
    setopt('fxNoiseA', 'ImageTint', '255,255,255,' .. math.random(150, 245))
    setopt('fxNoiseB', 'ImageTint', '255,255,255,' .. math.random(150, 245))
    SKIN:Bang('!SetVariable', 'PanelFill', '0,0,0,' .. (235 + math.random(0, 6)))
    changed = true
  end
  if glitchUntil == 0 and frame >= nextGlitchFrame then
    spawnGlitch()
    setopt('fxGlitch', 'Hidden', '0')
    glitchUntil = frame + GLITCH_FRAMES
    glitchStep = frame + 1
    nextGlitchFrame = frame + 26 + math.random(0, 30) -- next burst in ~4..9 s
    changed = true
  end
  if changed then
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
  end
  return 0
end
