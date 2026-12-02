-- A simulated "target" spell: cast at you from inside its range, aimed straight at you. It lands
-- `hit_delay` later plus its flight, wherever you go, unless parried.

local U = require("utils.all")

local S = U.state
local sqrt = math.sqrt
local atan = math.atan

local UPM = require("simulator.common").UPM
local caster = require("simulator.common").caster
local around = require("simulator.common").around

-- the spell cast at you standing at `o`, from angle `a`
local function shape(o, spell, rec, a)
  local range = U.ability_value(nil, spell, spell.range_prop, spell.range or 10)
  rec.from = around(o, a, range / UPM * (0.4 + 0.5 * math.random()))
  rec.yaw = atan(o.y - rec.from.y, o.x - rec.from.x)
  rec.caster = caster(rec, rec.yaw)
  local d = sqrt((o.x - rec.from.x) ^ 2 + (o.y - rec.from.y) ^ 2)
  rec.T = (spell.hit_delay or 0) + (spell.speed and d / spell.speed or 0)
end

-- one frame: it hits once its time is up (a parry turns that into "countered")
local function step(rec)
  return S.rt - rec.t0 >= rec.T and "hit" or nil
end

return {
  shape = shape,
  step = step,
}
