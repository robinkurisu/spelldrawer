-- A simulated "arc" spell: a lob (arming on landing, with its shockwave rolling out), or a dive
-- (Seismic Impact, Chimera Mk1): he rises, hovers aiming at you, then dives along his aim, nothing
-- marked while he hovers.

local U = require("utils.all")

local CFG = U.CFG
local S = U.state
local sqrt = math.sqrt

local UPM = require("simulator.common").UPM
local HERO_R = require("simulator.common").HERO_R
local lerp = require("simulator.common").lerp
local ranged_from = require("simulator.common").ranged_from

local ARC_TIME = 1.0 -- seconds a lob is in the air, for one without a `duration`
local ARC_HEIGHT = 3 -- meters a lob rises above the straight line (not a straight dive)
local RISE = 6 -- meters a diver rises before he hovers...
local RISE_TIME = 0.4 -- ...in this many seconds
local HOVER_MIN = 0.3 -- seconds a diver hovers, aiming, before he dives, at the least...
local HOVER_MAX = 1.5 -- ...and at the most
local DIVE_SPEED = 1500 -- units/s, for a dive without a `dive_speed` (Chimera Mk1's isn't in vdata)

-- a dive at you standing at `o`, from angle `a`, at `aim`: it lands `up` + its dive from the cast
local function shape_dive(o, spell, rec, a, aim)
  rec.from = ranged_from(o, a, spell)
  rec.land, rec.aim = aim, aim
  rec.reach = U.ability_value(nil, spell, spell.radius_prop, spell.radius or CFG.RADIUS)
  rec.hover = Vector(rec.from.x, rec.from.y, o.z + RISE * UPM)
  rec.up = RISE_TIME + HOVER_MIN + math.random() * (HOVER_MAX - HOVER_MIN)
  local d = sqrt((aim.x - rec.hover.x) ^ 2 + (aim.y - rec.hover.y) ^ 2 + (aim.z - rec.hover.z) ^ 2)
  rec.T = rec.up + (spell.dive_delay or d / (spell.dive_speed or DIVE_SPEED))
end

-- a lob at you standing at `o`, from angle `a`, at `aim`, thrown from 2 m up. A bomb that arms on
-- landing (`arm`) flies, lands, and blows that long after
local function shape_lob(o, spell, rec, a, aim)
  rec.from = ranged_from(o, a, spell)
  rec.from = Vector(rec.from.x, rec.from.y, o.z + 2 * UPM)
  rec.land, rec.aim = aim, aim
  rec.reach = U.ability_value(nil, spell, spell.radius_prop, spell.radius or CFG.RADIUS)
  rec.T = U.ability_number(nil, spell, spell.duration_prop) or spell.duration or ARC_TIME
  if spell.arm then
    rec.fly, rec.T = rec.T, rec.T + (type(spell.arm) == "table" and spell.arm[1] or spell.arm)
  end
end

-- once it has landed: a hit within its reach of you, or where its shockwave (`wave_radius`) passes
-- you as it rolls out to its edge over `wave_time`; nil while the wave is still rolling
local function landed(rec, o, el)
  local spell = rec.spell
  local d = sqrt((o.x - rec.land.x) ^ 2 + (o.y - rec.land.y) ^ 2) - HERO_R
  if d < rec.reach then
    return "hit"
  end

  local wave = spell.wave_radius
    and U.ability_value(nil, spell, spell.wave_radius_prop, spell.wave_radius)
  if not wave then
    return "dodged"
  end

  local u = (el - rec.T) / spell.wave_time
  if d < wave * math.min(1, u) then
    return "hit"
  end

  return u >= 1 and "dodged" or nil
end

-- a dive while he is up: nothing while he rises and hovers; then the dive, straight along his aim,
-- a point every ARC_DT as the drawing expects
local function diving(rec, el)
  if el < rec.up then
    rec.aim_spot, rec.path = nil, nil
    return
  end

  rec.aim_spot, rec.aim_at = rec.land, rec.spell.dive_speed and rec.first + rec.T or nil
  rec.path = {}
  for t = el, rec.T + CFG.ARC_DT / 2, CFG.ARC_DT do
    table.insert(rec.path, lerp(rec.hover, rec.land, math.min(1, (t - rec.up) / (rec.T - rec.up))))
  end
end

-- a lob in flight: the rest of its arc, a point every ARC_DT (its length is the time left); landed
-- and arming (`arm`), no flight left, its area lies where it landed
local function flying(rec, el)
  local fly = rec.fly or rec.T
  if el >= fly then
    rec.path, rec.lands_at = nil, rec.first + fly
    return
  end

  local h = rec.spell.gravity_scale == 0 and 0 or ARC_HEIGHT * UPM
  rec.path = {}
  for t = el, fly + CFG.ARC_DT / 2, CFG.ARC_DT do
    local u = math.min(1, t / fly)
    local p = lerp(rec.from, rec.land, u)
    table.insert(rec.path, Vector(p.x, p.y, p.z + 4 * h * u * (1 - u)))
  end
end

-- one frame of the lob or dive against you at `o`: "hit", "dodged", or nil while it is still coming
local function step(rec, o)
  local el = S.rt - rec.t0
  if el >= rec.T then
    return landed(rec, o, el)
  end

  if rec.hover then
    diving(rec, el)
  else
    flying(rec, el)
  end

  return nil
end

return {
  shape_dive = shape_dive,
  shape_lob = shape_lob,
  step = step,
}
