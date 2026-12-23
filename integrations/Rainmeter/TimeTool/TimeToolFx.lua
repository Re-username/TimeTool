-- TimeTool Clock cyberpunk FX: random noise flicker + scattered VHS glitch bursts (ASCII only)
local frame = 0
local fxTick = 0
local noiseFlip = false
local nextGlitchFrame = 0
local glitchUntil = 0
local glitchStep = 0
local PANEL_H = 193

local function setopt(meter, opt, val)
  SKIN:Bang('!SetOption', meter, opt, val)
end

-- Build a randomized glitch burst: 3..6 fill-only bars (no stroke), optional wide tear and white scan line.
local function spawnGlitch()
  local cols = { '44,201,255', '255,46,166', '255,255,255' }
  local top = 14
  local bottom = PANEL_H - 14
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
      local y = math.random(top, PANEL_H - 16)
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

function Initialize()
  frame = 0
  fxTick = 0
  noiseFlip = false
  glitchUntil = 0
  glitchStep = 0
  math.randomseed(os.time())
  nextGlitchFrame = 12 + math.random(0, 30)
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
    glitchUntil = frame + math.random(1, 3)      -- 160..480 ms burst
    glitchStep = frame + 1
    nextGlitchFrame = frame + 18 + math.random(0, 80) -- scattered next burst in ~2.9..15.7 s
    changed = true
  end
  if changed then
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
  end
  return 0
end
