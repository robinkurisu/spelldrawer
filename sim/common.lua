-- Shared by the simulated spells: where one is cast from and aimed at, the stand-in caster the
-- drawing code reads, and the distances that score it.
-- shortcut: casters stand on your floor and spells pass through walls; trace them to make it exact

local U = require("spelldrawer_util")

local CFG = U.CFG
local S = U.state
local sqrt = math.sqrt
local pi = math.pi
local UPM = CFG.UNITS_PER_M

local NEAR = 8 -- meters from you a ranged spell is cast from, at the least...
local FAR = 18 -- ...and at the most
local MISS = 1.5 -- meters a spell may be aimed off you, each way
local HERO_R = 20 -- units: your half-width, for whether a spell hit you
local LINE_SPEED = 1500 -- units/s, for a line or dash without a `speed`

-- a stand-in caster for the drawing code: valid, standing where `rec` has it now (`cur`, else
-- `from`: a dash moves it), aiming flat at `yaw` (radians)
local function caster(rec, yaw)
  return {
    valid = function() return true end,
    get_handle = function() return -1 end,
    get_origin = function() return rec.cur or rec.from end,
    m_angEyeAngles = { pitch = 0, yaw = math.deg(yaw) },
  }
end

-- the point `u` of the way from `a` to `b`
local function lerp(a, b, u)
  return Vector(a.x + (b.x - a.x) * u, a.y + (b.y - a.y) * u, a.z + (b.z - a.z) * u)
end

-- flat distance from `o` to the segment a-b
local function seg_dist(o, a, b)
  local ex, ey = b.x - a.x, b.y - a.y
  local along = ((o.x - a.x) * ex + (o.y - a.y) * ey) / math.max(1, ex * ex + ey * ey)
  local t = math.max(0, math.min(1, along))
  return sqrt((o.x - a.x - ex * t) ^ 2 + (o.y - a.y - ey * t) ^ 2)
end

-- the point `meters` from `o` at angle `a` (radians), on your floor
local function around(o, a, meters)
  return Vector(o.x + math.cos(a) * meters * UPM, o.y + math.sin(a) * meters * UPM, o.z)
end

-- a random miss, up to MISS each way, in units
local function miss()
  return (math.random() * 2 - 1) * MISS * UPM
end

-- A new cast at you standing at `o`: its stand-in group, the angle round you it comes from, and
-- where it aims (you, up to MISS off each way).
local function start(o, spell)
  local a = math.random() * 2 * pi
  local aim = Vector(o.x + miss(), o.y + miss(), o.z)
  local rec = { spell = spell, sim = true, first = S.now, t0 = S.rt }
  return rec, a, aim
end

-- where a ranged spell is cast from: NEAR to FAR off, at angle `a`. A wide lane (Itani Lo Sahn's
-- 7 m) at least 3 m past its own width: from 8 m it was on you the frame it was cast
local function ranged_from(o, a, spell)
  local near = math.max(NEAR, (spell.motion == "line" and spell.width or 0) + 3)
  return around(o, a, near + math.random() * (FAR - NEAR))
end

return {
  UPM = UPM,
  NEAR = NEAR,
  FAR = FAR,
  HERO_R = HERO_R,
  LINE_SPEED = LINE_SPEED,
  caster = caster,
  lerp = lerp,
  seg_dist = seg_dist,
  around = around,
  start = start,
  ranged_from = ranged_from,
}
