-- A simulated "wall" spell: a line of hands laid across your way from its caster, you on it up to
-- its width off its middle. It takes you if you are still on it as its hands pop, WALL_TIME on.

local U = require("utils.all")

local S = U.state
local sqrt = math.sqrt
local atan = math.atan

local UPM = require("simulator.common").UPM
local NEAR = require("simulator.common").NEAR
local FAR = require("simulator.common").FAR
local HERO_R = require("simulator.common").HERO_R
local caster = require("simulator.common").caster
local lerp = require("simulator.common").lerp
local seg_dist = require("simulator.common").seg_dist
local around = require("simulator.common").around

local WALL_TIME = 1.1 -- seconds from a wall laid to its hands popping (Grasping Hands' GroundAuraPopDelay)
local WALL_LEN = 14 -- meters of it (ZombieWallLength)

-- the wall laid across you standing at `o`, its caster at angle `a`, with its hands 1 m apart as
-- the game lays them
local function shape(o, spell, rec, a)
  local len = WALL_LEN * UPM
  rec.from = around(o, a, NEAR + math.random() * (FAR - NEAR))
  local dx, dy = o.x - rec.from.x, o.y - rec.from.y
  local n = sqrt(dx * dx + dy * dy)
  local w = (spell.width or U.CFG.LANE_WIDTH) * UPM
  local shift = (math.random() * 2 - 1) * w
  local c = Vector(o.x + dx / n * shift, o.y + dy / n * shift, o.z)
  local ux, uy = -dy / n * len / 2, dx / n * len / 2
  rec.wall = { Vector(c.x - ux, c.y - uy, o.z), Vector(c.x + ux, c.y + uy, o.z) }

  local cps, k = {}, math.floor(len / UPM)
  for i = 0, k do
    table.insert(cps, { origin = lerp(rec.wall[1], rec.wall[2], i / k) })
  end

  rec.particles = { { name = "sim", control_points = cps } }
  rec.reach, rec.yaw = w, atan(dy, dx)
  rec.caster, rec.T = caster(rec, rec.yaw), WALL_TIME
end

-- one frame: once its hands pop, a hit if you are still on it
local function step(rec, o)
  if S.rt - rec.t0 < rec.T then
    return nil
  end

  return seg_dist(o, rec.wall[1], rec.wall[2]) < rec.reach + HERO_R and "hit" or "dodged"
end

return {
  shape = shape,
  step = step,
}
