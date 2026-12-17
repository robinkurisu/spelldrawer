-- The Spell Simulator's fake spells: a copy of a real spell's danger area (`spawn`), a lane, a
-- circle or a cone, with how far a spot is outside it (`gap`), whether it hit you as it went off
-- (`judge`), the area Evade plans on (`area`) and its drawing (`draw`). simulator/handlers.lua fires
-- them and keeps those up.

local U = require("utils.all")
local SPELLS = require("spells.all")

local CFG = U.CFG
local S = U.state
local abs = math.abs
local atan = math.atan
local cos = math.cos
local sin = math.sin
local sqrt = math.sqrt
local pi = math.pi

local project = require("draw.shapes").project
local rgba = require("draw.shapes").rgba
local quad = require("draw.shapes").quad
local arc_pts = require("draw.shapes").arc_pts
local stroke = require("draw.shapes").stroke
local world_ring = require("draw.shapes").world_ring
local ground_fan = require("draw.shapes").ground_fan

local M = CFG.UNITS_PER_M
local PAD = CFG.HERO_R -- units: an area's edge this close to your middle touches your body
-- units from you a lane starts, less for a spell of shorter range: the fastest shot (89 m/s) is
-- 0.2 s off, just over the default Reaction Time, the slowest (18 m/s) over a second
local DIST = 20 * M
-- units off you a spell is aimed at most: some dead on, some a near miss, as an enemy's aim. A
-- lane 0.75 m a side aimed that far off still clips you one time in two
local SCATTER = 1.5 * M
local PAST = 10 * M -- units a lane runs on past where it is aimed
local LANE_TOP = 40 -- units a lane's box reaches over its path at most (draw/line's BOX_HALF_HEIGHT)
local LANE_STEPS = 12 -- pieces a lane's edges are drawn in, so they still draw with one end off screen
local CONE_STAND = 0.6 -- a cone's caster stands this share of its reach from where it is aimed
-- A circle wider than BIG is centred off you, so you stand BIG_IN inside its edge. On you, no dash
-- or escape spell reaches its edge (Air Drop's and Rule, Ratannia!'s 20 m): every one hit, and the
-- dodge gave up the wave's other spells to it (2026-12-04, 13 of 13 in three runs)
local BIG = 12 * M
local BIG_IN = 6 * M
local COLOR = Color(255, 255, 255) -- every fake spell: white
local KIND = { line = "lane", aura = "circle", arc = "circle", cone = "cone" } -- a `motion` as an area's kind

-- The spells a fake copy can be made of: a line with a speed and a range, a ring or a cone. One
-- cast at a hero has no area to fire, and a wall none that goes off
local REAL = {}
for _, s in ipairs(SPELLS) do
  if KIND[s.motion] and (s.motion ~= "line" or s.speed and s.range) then
    REAL[#REAL + 1] = s
  end
end

-- The seeded scenarios that can be mixed into a spawn: a shockwave rolling out from where it
-- lands (a spell with a wave), and an area that stays dangerous after it goes off (an aura that
-- lingers). Built from the spell registry so their sizes and times are the real ones.
local WAVES, LINGERS = {}, {}
do
  for _, s in ipairs(SPELLS) do
    if s.wave_radius and s.wave_time then
      WAVES[#WAVES + 1] = s
    end

    if s.motion == "aura" and s.lingers ~= false
      and (s.duration or s.duration_prop or s.prepare) then
      LINGERS[#LINGERS + 1] = s
    end
  end
end

-- units of `prop` through the ability-scaling path, or `default_m` meters; `scaled` false keeps
-- the raw entry values the simulator used before the ability path
local function size(owner, spell, prop, default_m, scaled)
  if not scaled then
    return default_m * M
  end

  return U.ability_value(owner, spell, prop, default_m)
end

-- seconds of `prop` when the ability reads one, else `fallback`; `scaled` false keeps the raw entry
local function timing(owner, spell, prop, fallback, scaled)
  if not scaled then
    return fallback
  end

  local v = prop and U.ability_number(owner, spell, prop)
  return v or fallback
end

-- a cone's whole angle in degrees, read through its ability property when scaled
local function cone_angle(owner, spell, scaled)
  if scaled then
    return U.ability_number(owner, spell, spell.angle_prop) or spell.angle or CFG.CONE_ANGLE
  end

  return spell.angle or CFG.CONE_ANGLE
end

-- the side world angle `a` from you is on, with you looking along `yaw`: 1 your front, then
-- clockwise (score's SECTORS). A yaw turns left as it grows
local function sector(a, yaw)
  return math.floor(((yaw - a + pi / 8) % (2 * pi)) / (pi / 4)) + 1
end

-- A new fake spell at you, standing at `o` and looking along `yaw`: a copy of a spell of REAL
-- picked at random, from a side picked at random. `opts` may carry:
--   owner      the ability owner whose scaling to read (nil: the spells' baseline values)
--   scaled     false keeps the raw entry sizes/timings (the old simulator behavior)
--   scenarios  false keeps only the base shapes, with no seeded waves or lingering areas
--   kind, spell (its entry), born (S.now), sector, z, r; warn, the seconds it gives you from
--   showing to hitting; ox, oy, where you stood; stamina, yours then (nil when it doesn't read)
--   lane:   x, y to bx, by, `len` long; speed (units/s); rt0, the S.rt it showed, and `delay`,
--           the seconds its shot waits before it leaves
--   circle: x, y; at, the S.now it goes off; grow (units/s), lingers, big, prep for the planner
--   cone:   x, y its caster's spot, yaw its aim, half its half angle; at
-- `warn`: Warning Time, the seconds a circle or cone with no time of its own gives you
local function spawn(o, yaw, warn, opts)
  opts = opts or {}
  local owner = opts.owner
  local scaled = opts.scaled ~= false
  local scenarios = opts.scenarios ~= false
  local real, kind, scenario
  if scenarios and math.random() < 0.25 then
    if #LINGERS > 0 and (#WAVES == 0 or math.random() < 0.5) then
      real, kind, scenario = LINGERS[math.random(#LINGERS)], "circle", "linger"
    elseif #WAVES > 0 then
      real, kind, scenario = WAVES[math.random(#WAVES)], "circle", "grow"
    end
  end

  if not real then
    real = REAL[math.random(#REAL)]
    kind = KIND[real.motion]
  end

  -- where it is aimed: up to SCATTER off you (a big circle further), a circle toward the side it
  -- is said to come from
  local a = math.random() * 2 * pi
  local off = math.random() * SCATTER
  local radius
  if scenario == "grow" then
    radius = size(owner, real, real.wave_radius_prop, real.wave_radius, scaled)
    -- start the wave somewhere across you so its front has to reach you
    off = radius * (0.2 + 1.2 * math.random())
  elseif kind == "circle" then
    radius = size(owner, real, real.radius_prop,
      real.radius or (real.motion == "aura" and CFG.AURA_RADIUS or CFG.RADIUS), scaled)
    if radius > BIG then
      off = radius - BIG_IN
    end
  end

  local oa = kind == "circle" and a or math.random() * 2 * pi
  local ax, ay = o.x + cos(oa) * off, o.y + sin(oa) * off
  local sp = {
    kind = kind,
    spell = real,
    born = S.now,
    z = o.z,
    sector = (kind ~= "circle" or off > M) and sector(a, yaw) or 0,
    scenario = scenario,
  }

  if kind == "lane" then
    local range = size(owner, real, real.range_prop, real.range, scaled)
    local d = math.max(0, math.min(DIST, range - M)) -- so it reaches you
    sp.len = math.max(1, math.min(range, d + PAST))
    sp.x, sp.y = ax + cos(a) * d, ay + sin(a) * d
    sp.bx, sp.by = sp.x - cos(a) * sp.len, sp.y - sin(a) * sp.len
    sp.r = size(owner, real, real.width_prop, real.width or CFG.LANE_WIDTH, scaled)
    sp.speed = real.speed
    sp.rt0, sp.delay = S.rt, timing(owner, real, real.release_prop, real.release or 0, scaled)
    sp.warn = sp.delay + math.max(0, d - sp.r) / sp.speed
  elseif kind == "circle" then
    sp.x, sp.y = ax, ay
    sp.r = radius
    if scenario == "grow" then
      local wave_time = timing(owner, real, real.wave_time_prop, real.wave_time, scaled)
      sp.grow = radius / math.max(0.01, wave_time)
      sp.at = S.now + wave_time
      sp.warn = math.max(0, (off - PAD) / sp.grow)
    else
      sp.at = S.now + timing(owner, real, real.release_prop, real.release or warn, scaled)
      if scenario == "linger" then
        local dur = timing(owner, real, real.duration_prop, real.duration or 1, scaled)
        sp.lingers = true
        sp.linger_until = sp.at + dur
      else
        sp.lingers = real.lingers
      end

      sp.big = real.big_area == true or nil
      sp.prep = real.prepare
    end
  else
    sp.r = size(owner, real, real.range_prop, real.range or CFG.CONE_RANGE, scaled)
    sp.half = math.rad(cone_angle(owner, real, scaled) / 2)
    sp.x, sp.y = ax + cos(a) * sp.r * CONE_STAND, ay + sin(a) * sp.r * CONE_STAND
    sp.yaw = a + pi -- back at where it is aimed
    sp.at = S.now + timing(owner, real, real.cone_time_prop, real.cone_time or warn, scaled)
  end

  sp.warn = sp.warn or sp.at - S.now
  sp.ox, sp.oy = o.x, o.y
  local ok, stamina = pcall(HERO_LIB.get_stamina, S.me)
  sp.stamina = ok and tonumber(stamina) or nil

  return sp
end
-- units lane `sp`'s shot is along it now
local function travelled(sp)
  return math.min(sp.len, math.max(0, S.rt - sp.rt0 - sp.delay) * sp.speed)
end

-- units (x, y) is outside area `sp`: under 0 inside it. A lane: off its sides, wherever along it.
-- A growing circle (`grow`): off the wave front now, before it reaches its full `r`.
local function gap(sp, x, y)
  local dx, dy = x - sp.x, y - sp.y
  if sp.kind == "lane" then
    return abs(dx * (sp.by - sp.y) - dy * (sp.bx - sp.x)) / sp.len - sp.r
  end

  local d = sqrt(dx * dx + dy * dy)
  if sp.kind == "cone" then
    local turn = abs((atan(dy, dx) - sp.yaw + pi) % (2 * pi) - pi) - sp.half
    if turn > 0 then -- beside the fan: off its nearer edge
      return math.max(d - sp.r, d * sin(math.min(turn, pi / 2)))
    end
  end

  if sp.grow then
    local reach = math.min(sp.r, math.max(0, (S.now - sp.born) * sp.grow))
    return d - reach
  end

  return d - sp.r
end

-- Fake spell `sp` against you at `o`, exact (no Safety Margin): nil while it is still to go off;
-- "hit" with its edge inside your body, and the units it reaches into it; else "dodged" and the
-- units it missed your body by (nil for a lane that never got to you). A ring or cone is judged as it goes off. A lane's shot is judged
-- over what it flew this frame, so a fast one can't skip over you.
-- shortcut: judged flat, a jump over a lane is a hit, and a wall stops no fake spell; give `o` a
-- height check and the lane a trace if those are to be tested
local function judge(sp, o)
  local g = gap(sp, o.x, o.y)
  if sp.kind ~= "lane" then
    -- a wave hits when its front reaches you, before it reaches its full radius
    if sp.grow then
      if g < PAD then
        return "hit", PAD - g
      end

      if S.now >= sp.at then
        return "dodged", g - PAD
      end

      return nil
    end

    -- an area that lingers is still a hit whenever you are in it up to its `linger_until`
    if sp.linger_until then
      if S.now < sp.at then
        return nil
      end

      if g < PAD then
        return "hit", PAD - g
      end

      if S.now >= sp.linger_until then
        return "dodged", g - PAD
      end

      return nil
    end

    if S.now < sp.at then
      return nil
    end

    if g < PAD then
      return "hit", PAD - g
    end

    return "dodged", g - PAD
  end

  if S.rt - sp.rt0 < sp.delay then
    return nil
  end

  local s, was, reach = travelled(sp), sp.s or 0, sp.r + PAD
  sp.s = s
  local me = ((o.x - sp.x) * (sp.bx - sp.x) + (o.y - sp.y) * (sp.by - sp.y)) / sp.len -- you, along it
  if g < PAD and me >= was - reach and me <= s + reach then
    return "hit", PAD - g
  end

  if s - reach > me or s >= sp.len then
    -- stepped in behind its shot, or past either end: no near thing to measure
    return "dodged", g >= PAD and me > 0 and me < sp.len and g - PAD or nil
  end

  return nil
end

-- fake spell `sp` as the danger area Evade plans on, shaped as the drawers' own (draw/line,
-- draw/marker, draw/cone)
local function area(sp)
  local z = { kind = sp.kind, x = sp.x, y = sp.y, z = sp.z, r = sp.r }
  z.cc = sp.spell and sp.spell.cc
  z.urgent = sp.urgent
  if sp.kind ~= "lane" then
    z.at, z.yaw, z.half = sp.at, sp.yaw, sp.half
    z.grow = sp.grow
    z.lingers = sp.lingers
    z.big = sp.big
    z.prep = sp.prep
    return z
  end

  local u = travelled(sp) / sp.len
  local wait = sp.delay - (S.rt - sp.rt0)
  z.bx, z.by, z.bz = sp.bx, sp.by, sp.z
  z.top = math.min(sp.r, LANE_TOP)
  z.px, z.py = sp.x + (sp.bx - sp.x) * u, sp.y + (sp.by - sp.y) * u
  z.speed = sp.speed
  z.delay = wait > 0 and wait or nil
  return z
end

-- a lane on the ground: its two edges, filled between, and a ring where its shot is (`z`'s px, py)
local function draw_lane(sp, z)
  local nx, ny = -(sp.by - sp.y) / sp.len * sp.r, (sp.bx - sp.x) / sp.len * sp.r
  local left, right = {}, {}
  for i = 0, LANE_STEPS do
    local x = sp.x + (sp.bx - sp.x) * i / LANE_STEPS
    local y = sp.y + (sp.by - sp.y) * i / LANE_STEPS
    left[i + 1] = project(Vector(x + nx, y + ny, sp.z + 4)) or false
    right[i + 1] = project(Vector(x - nx, y - ny, sp.z + 4)) or false
  end

  for i = 2, #left do
    quad(left[i - 1], left[i], right[i], right[i - 1], rgba(COLOR, 28))
  end

  stroke(left, rgba(COLOR, 230), 2)
  stroke(right, rgba(COLOR, 230), 2)
  world_ring(Vector(z.px, z.py, sp.z + 4), sp.r, rgba(COLOR, 255), 2, 16)
end

-- A fake spell, drawn whatever the Visuals switches say: you can't test against what you can't
-- see. A ring or cone fills from its middle as its time runs out.
local function draw_spell(sp, z)
  if sp.kind == "lane" then
    return draw_lane(sp, z)
  end

  local c = Vector(sp.x, sp.y, sp.z + 4) -- just above the floor, so it doesn't flicker into it
  local done = math.max(0, math.min(1, (S.now - sp.born) / math.max(0.01, sp.at - sp.born)))
  if sp.kind == "circle" then
    ground_fan(c, sp.r, 0, 2 * pi, 32, COLOR, 28)
    world_ring(c, sp.r * done, rgba(COLOR, 180), 1.5, 24)
    return
  end

  local a0, a1 = sp.yaw - sp.half, sp.yaw + sp.half
  ground_fan(c, sp.r, a0, a1, 16, COLOR, 28)
  stroke(arc_pts(c, sp.r * done, a0, a1, 12), rgba(COLOR, 180), 1.5)
end

return {
  spawn = spawn,
  gap = gap,
  judge = judge,
  area = area,
  draw = draw_spell,
}
