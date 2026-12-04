-- Simulated spells centred on their caster: a cone (a melee swing) or a ring ("aura") cast close
-- enough that you are in it, and an aura dash at you (Leaping Slash): she winds up, dashes at where
-- she aimed, and slashes a ring where she stops.

local U = require("utils.all")

local CFG = U.CFG
local S = U.state
local sqrt = math.sqrt
local abs = math.abs
local atan = math.atan
local pi = math.pi

local UPM = require("simulator.common").UPM
local HERO_R = require("simulator.common").HERO_R
local LINE_SPEED = require("simulator.common").LINE_SPEED
local caster = require("simulator.common").caster
local lerp = require("simulator.common").lerp
local around = require("simulator.common").around

local CONE_TIME = 0.6 -- seconds a cone is up, for one without a `cone_time`
local AURA_TIME = 1.5 -- seconds an aura is up, for one without a `duration`

-- A dash at you standing at `o`, from angle `a`, at `aim` (you, up to MISS off): stopping short at
-- her range, the ring `land_offset` past where she stops. Cast from up to past her range, so some
-- fall short.
local function shape_dash(o, spell, rec, a, aim)
  local range = U.ability_value(nil, spell, spell.dash_range_prop, spell.dash_range)
  rec.reach = U.ability_value(nil, spell, spell.radius_prop, spell.radius or CFG.AURA_RADIUS)
  rec.from = around(o, a, range / UPM * (0.5 + 0.7 * math.random()))
  local dx, dy = aim.x - rec.from.x, aim.y - rec.from.y
  local len = sqrt(dx * dx + dy * dy)
  local go, past = math.min(len, range), (spell.land_offset or 0) * UPM
  rec.dash_to = Vector(rec.from.x + dx / len * go, rec.from.y + dy / len * go, o.z)
  rec.slash = Vector(rec.dash_to.x + dx / len * past, rec.dash_to.y + dy / len * past, o.z)
  rec.yaw, rec.windup = atan(dy, dx), spell.windup or 0
  rec.T = rec.windup + go / (spell.dash_speed or LINE_SPEED)
  rec.caster = caster(rec, rec.yaw)
end

-- A cone or ring cast at you standing at `o`, from angle `a`, close enough that you are in it. A
-- blast ring told by its charge (Concussive Combustion): charging from the cast, it blows at
-- `release`.
local function shape_area(o, spell, rec, a)
  local cone = spell.motion == "cone"
  rec.reach = cone and U.ability_value(nil, spell, spell.range_prop, spell.range or CFG.CONE_RANGE)
    or U.ability_value(nil, spell, spell.radius_prop, spell.radius or CFG.AURA_RADIUS)
  rec.from = around(o, a, rec.reach / UPM * (0.3 + 0.5 * math.random()))
  rec.yaw = atan(o.y - rec.from.y, o.x - rec.from.x)
  rec.caster, rec.cone_at = caster(rec, rec.yaw), S.now
  rec.T = cone and (spell.cone_time or CONE_TIME)
    or U.ability_number(nil, spell, spell.duration_prop) or spell.duration or AURA_TIME
  if not cone and spell.release and spell.lingers == false then
    rec.charge_at, rec.charge_until, rec.T = S.now, S.now + spell.charge_max, spell.release
  end
end

-- the dash: its wind-up (its end is when she leaves), then the dash; the slash only where it ends
local function step_dash(rec, o, el)
  local fly = el - rec.windup
  rec.fires_at = fly < 0 and rec.first + rec.windup or nil
  if fly >= 0 then
    rec.cur = lerp(rec.from, rec.dash_to, math.min(1, fly / math.max(1e-3, rec.T - rec.windup)))
  end

  if el < rec.T then
    return nil
  end

  local d = sqrt((o.x - rec.slash.x) ^ 2 + (o.y - rec.slash.y) ^ 2)
  return d < rec.reach + HERO_R and "hit" or "dodged"
end

-- One frame of the cone, ring or dash against you at `o`: "hit", "dodged", or nil while it is still
-- coming. Seen this frame, as the drawing hides a trigger that hasn't been seen lately.
local function step(rec, o)
  local spell, el = rec.spell, S.rt - rec.t0
  rec.cone_seen, rec.mod_at = S.now, S.now
  if rec.dash_to then
    return step_dash(rec, o, el)
  end

  if el < rec.T then
    return nil
  end

  local dx, dy = o.x - rec.from.x, o.y - rec.from.y
  local d = sqrt(dx * dx + dy * dy)
  if d >= rec.reach + HERO_R then
    return "dodged"
  end

  if spell.motion == "aura" or d < HERO_R then
    return "hit"
  end

  local half = math.rad((U.ability_number(nil, spell, spell.angle_prop) or spell.angle
    or CFG.CONE_ANGLE) / 2)
  local off = abs((atan(dy, dx) - rec.yaw + pi) % (2 * pi) - pi)
  return off <= half + HERO_R / d and "hit" or "dodged"
end

return {
  shape_dash = shape_dash,
  shape_area = shape_area,
  step = step,
}
