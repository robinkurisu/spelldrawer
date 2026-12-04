-- A simulated "line" spell: a lane from its caster through where it aimed, for the spell's range,
-- at chest height. A wind-up or held charge first, then the shot flies, swept each frame so a fast
-- shot can't skip past you; a lane that ends in an area hits there too.

local U = require("utils.all")

local CFG = U.CFG
local S = U.state
local sqrt = math.sqrt

local UPM = require("simulator.common").UPM
local HERO_R = require("simulator.common").HERO_R
local LINE_SPEED = require("simulator.common").LINE_SPEED
local lerp = require("simulator.common").lerp
local seg_dist = require("simulator.common").seg_dist
local ranged_from = require("simulator.common").ranged_from

-- the lane cast at you standing at `o`, from angle `a`, aimed at `aim`
local function shape(o, spell, rec, a, aim)
  rec.from = ranged_from(o, a, spell)
  local dx, dy = aim.x - rec.from.x, aim.y - rec.from.y
  local len, range, z = sqrt(dx * dx + dy * dy), U.line_range(nil, spell), o.z + CFG.BODY_Z
  local to = Vector(rec.from.x + dx / len * range, rec.from.y + dy / len * range, z)
  rec.path = { Vector(rec.from.x, rec.from.y, z), to }
  rec.land = Vector(to.x, to.y, o.z) -- where a lane that ends in an area has it
  rec.reach, rec.speed = (spell.width or CFG.LANE_WIDTH) * UPM, spell.speed or LINE_SPEED
  rec.windup = spell.windup or 0
  -- a held dash (`charge_max`): charged from when he can first let go to its most, untimed
  -- meanwhile
  if spell.charge_max then
    local lo = spell.release_from or spell.release or 0.25
    rec.windup, rec.charge = lo + math.random() * (spell.charge_max - lo), true
  end

  rec.T = rec.windup + range / rec.speed
end

-- One frame of the lane against you at `o`: "hit", "dodged", or nil while it is still coming.
-- During its wind-up the caster aims and the lane is drawn from him, as detection's wind-up group
-- is (`mod`, the shot leaving at `fires_at`).
local function step(rec, o)
  local spell, el = rec.spell, S.rt - rec.t0
  local fly = el - rec.windup
  if fly < 0 then
    rec.mod, rec.pos, rec.charging = true, rec.path[1], rec.charge
    rec.fires_at = not rec.charge and rec.first + rec.windup or nil
    return nil
  end

  rec.mod, rec.fires_at, rec.charging = nil, nil, nil
  local p = lerp(rec.path[1], rec.path[2], math.min(1, fly / (rec.T - rec.windup)))
  -- swept since last frame, so a fast shot can't skip past you
  if seg_dist(o, rec.pos or rec.path[1], p) < rec.reach + HERO_R then
    return "hit"
  end

  rec.pos = p
  if el < rec.T then
    return nil
  end

  if not spell.radius_prop then
    return "dodged"
  end

  local at = U.ahead(rec.land, rec.path, spell.land_offset)
  local r = U.ability_value(nil, spell, spell.radius_prop, spell.radius or CFG.RADIUS)
  return sqrt((o.x - at.x) ^ 2 + (o.y - at.y) ^ 2) < r + HERO_R and "hit" or "dodged"
end

return {
  shape = shape,
  step = step,
}
