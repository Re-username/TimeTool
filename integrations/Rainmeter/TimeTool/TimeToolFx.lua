-- TimeTool Clock cyberpunk FX: random noise flicker + occasional VHS glitch bars (ASCII only)
local frame = 0
local fxTick = 0
local noiseFlip = false
local nextGlitchFrame = 0
local glitchUntil = 0
local PANEL_H = 193

local function setopt(meter, opt, val)
  SKIN:Bang('!SetOption', meter, opt, val)
end

function Initialize()
  frame = 0
  fxTick = 0
  noiseFlip = false
  glitchUntil = 0
  math.randomseed(os.time())
  nextGlitchFrame = 40 + math.random(0, 80)
end

function Update()
  frame = frame + 1
  local changed = false
  if glitchUntil > 0 and frame >= glitchUntil then
    setopt('fxGlitch', 'Hidden', '1')
    glitchUntil = 0
    changed = true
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
    if frame >= nextGlitchFrame and glitchUntil == 0 then
      local cols = { '44,201,255', '255,46,166', '255,255,255' }
      for i = 1, 4 do
        local key = (i == 1) and 'Shape' or ('Shape' .. i)
        local shape
        if i == 4 then
          local y = math.random(16, PANEL_H - 16)
          shape = 'Rectangle 12,' .. y .. ',296,1,0 | Fill Color 255,255,255,' .. math.random(45, 95)
        else
          local w = math.random(24, 296)
          local hh = math.random(1, 3)
          local x = math.random(12, 308 - w)
          local y = math.random(12, PANEL_H - 12 - hh)
          local c = cols[math.random(1, 3)]
          shape = 'Rectangle ' .. x .. ',' .. y .. ',' .. w .. ',' .. hh .. ',0 | Fill Color ' .. c .. ',' .. math.random(26, 78)
        end
        setopt('fxGlitch', key, shape)
      end
      setopt('fxGlitch', 'Hidden', '0')
      glitchUntil = frame + 1
      nextGlitchFrame = frame + 120 + math.random(0, 180)
      changed = true
    end
  end
  if changed then
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
  end
  return 0
end
