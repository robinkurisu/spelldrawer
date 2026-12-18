-- Landing prediction: where a projectile, dash or dive goes from its position, velocity or its
-- caster's aim. Pure geometry over wall traces; the other detect modules decide what to predict.

local U = require("utils.all")

local CFG = U.CFG
local try = U.try
local field = U.field
local valid = U.valid
local trace_line = U.trace_line
local sqrt = math.sqrt
local M = CFG.UNITS_PER_M

local DIVE_DOWN = math.sin(math.rad(20)) -- a dive heads 20+ deg down (vdata 30, less margin)
local DIVE_MIN_PITCH = 30 -- deg down a hero must aim to dive (m_flMinAimAngle)
local DIVE_FROM = 52 -- units above the feet a dive is aimed from (measured)
local ARC_STRIDE = 5 -- arc points per wall trace: one per point was too slow

-- a vector's length
local function len(v)
  return sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
end

-- `flat`: map distance only, heights ignored
local function dist(a, b, flat)
  local dx = a.x - b.x
  local dy = a.y - b.y
  local dz = flat and 0 or a.z - b.z
  return sqrt(dx * dx + dy * dy + dz * dz)
end

-- squared distance, to compare distances without a square root
local function dist2(a, b)
  return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2
end

-- the point `f` of the way from `a` to `b`, raised `dz`
local function lerp(a, b, f, dz)
  local x = a.x + (b.x - a.x) * f
  local y = a.y + (b.y - a.y) * f
  local z = a.z + (b.z - a.z) * f + (dz or 0)
  return Vector(x, y, z)
end

-- `p` moved `dz` up
local function raise(p, dz)
  return Vector(p.x, p.y, p.z + dz)
end

-- the floor under `p`, up to 1000 u below (returns `p` if nothing hit)
local function ground_below(p, ignore, walls_only)
  local top = raise(p, 10)
  local frac = trace_frac(top, raise(p, -1000), ignore, walls_only)
  if not frac or frac >= 1 then
    return p
  end

  return Vector(p.x, p.y, top.z - 1010 * frac)
end

-- `p` moved `k` times `dir`
local function along(p, dir, k)
  return Vector(p.x + dir.x * k, p.y + dir.y * k, p.z + dir.z * k)
end

-- how much of `from`->`to` a trace clears (1: nothing hit; nil: the trace failed), and the trace
local function trace_frac(from, to, ignore, walls_only)
  local ok, tr = pcall(trace_line, from, to, ignore, walls_only)
  local frac = ok and tr and field(tr, "fraction")
  if type(frac) ~= "number" then
    return nil, ok and tr or nil
  end

  return frac, tr
end

-- the server's gravity, or CFG.GRAVITY_FALLBACK when it doesn't read
local function gravity()
  local g = try(convar and convar.sv_gravity, "float")
  if type(g) == "number" and g > 0 then
    return g
  end

  return CFG.GRAVITY_FALLBACK
end

-- a spell's downward acceleration: gravity times its `gravity_scale`
local function gravity_of(spell)
  return -gravity() * (spell.gravity_scale or 1)
end

-- whether velocity `v` is a `dive_min_speed` spell's dive (fast and headed down), and its speed
local function diving(v, spell)
  local speed = len(v)
  return speed >= spell.dive_min_speed and -v.z >= speed * DIVE_DOWN, speed
end

-- ends an arc's path where it hit, `frac` of the way from `from` (path point `from_n`) to `to`;
-- the points past the hit go, so the path's length stays its flight time
local function end_at_hit(path, from, to, from_n, frac)
  local hit = lerp(from, to, frac, 4)
  for k = #path, from_n + math.floor(frac * ARC_STRIDE) + 1, -1 do
    path[k] = nil
  end

  table.insert(path, hit)
  return hit, path
end

-- "arc" motion from `o` at `v`: where it lands and its path, one point per CFG.ARC_DT, so the
-- path's length is its flight time. nil if it never lands. `ignore`: the projectile itself.
local function predict_arc(o, v, spell, ignore)
  -- drawn only once he dives
  if spell.dive_min_speed and not diving(v, spell) then
    return nil
  end

  local g = gravity_of(spell)
  -- a gravity-less dive not yet heading down lands straight below, unless drawn only near impact
  if g == 0 and v.z > -100 then
    if spell.land_window then
      return nil
    end

    v = Vector(0, 0, -1000)
  end

  if len(v) < 100 then
    return nil
  end

  local dt = CFG.ARC_DT
  local pos = Vector(o.x, o.y, o.z)
  local vz = v.z
  local path = { pos }
  local from = pos
  local from_n = 1

  for i = 1, 250 do
    pos = Vector(pos.x + v.x * dt, pos.y + v.y * dt, pos.z + vz * dt + 0.5 * g * dt * dt)
    vz = vz + g * dt
    table.insert(path, pos)

    -- one wall trace per ARC_STRIDE points along their chord: the arc sags ~1 unit off it
    if i % ARC_STRIDE == 0 then
      local frac = trace_frac(from, pos, ignore)
      if frac and frac < 1 then
        return end_at_hit(path, from, pos, from_n, frac)
      end

      if pos.z < -12000 then
        return nil
      end

      from = pos
      from_n = #path
    end
  end

  return nil
end

-- `bounce` (Consecrating Grenade): its fuse (`arm`) runs from its first touch while it bounces
-- on, keeping its ground speed and turning its fall up at `bounce` of itself. `path` (from
-- predict_arc) runs to the next touch, `v` is its velocity now, `left` the seconds to the blast.
-- Returns where it blows and its path up to there.
-- shortcut: every touch is taken for the floor, so a wall sends it on instead of back
local function bounce_on(path, v, left, spell, ignore)
  local dt = CFG.ARC_DT
  local g = gravity_of(spell)
  local from = 1 -- the path point this hop left from

  for _ = 1, 4 do
    if (#path - 1) * dt >= left then
      break
    end

    v = Vector(v.x, v.y, -(v.z + g * (#path - from) * dt) * spell.bounce)
    local land, more = predict_arc(path[#path], v, spell, ignore)
    if not land then
      break
    end

    from = #path
    for k = 2, #more do
      table.insert(path, more[k])
    end
  end

  -- the blast lies between two points, by time
  local at = math.max(0, math.min(#path - 1, left / dt))
  local i = math.floor(at) + 1
  local cut = {}
  for k = 1, i do
    cut[k] = path[k]
  end

  cut[i + 1] = lerp(path[i], path[math.min(#path, i + 1)], at % 1)
  return cut[i + 1], cut
end

-- "line" motion: on from `o` at `v` for what `range` leaves since `start`, stopped by walls
-- unless `through`. A shot with a `body` radius stops that far off the wall. Returns its end
-- and a lane drawn from `from` (default `start`).
local function predict_line(o, v, ignore, start, range, from, through, body)
  from = from or start
  local speed = len(v)
  if speed < 100 then
    return nil
  end

  local left = range - dist(o, start)
  if left <= 0 then
    return nil
  end

  local e = along(o, v, left / speed)
  if through then
    return e, { from, e }
  end

  -- walls only: whether a unit stops it is Unit Collision's call
  local frac, tr = trace_frac(o, e, ignore, true)
  if frac and frac < 1 then
    -- a body stops short of where its centre line meets the wall, more so the flatter it
    -- comes in
    local n = body and field(tr, "normal")
    local cos = n and math.abs(n.x * v.x + n.y * v.y + n.z * v.z) / speed
    if cos then
      frac = frac - math.min(body / cos, left * frac) / left
    end

    e = lerp(o, e, frac)
  end

  return e, { from, e }
end

-- Where `hero` aims at the ground within `aim_land` m; nil if no ground is in reach. With
-- `dive`, nil unless he aims DIVE_MIN_PITCH down. `dive == "clamp"` (he dives already) takes a
-- flatter aim as DIVE_MIN_PITCH down and aims from DIVE_FROM above his feet: from his eyes he
-- landed short.
local function aim_spot(hero, spell, dive)
  local f, src = U.aim_dir(hero)
  local o = f and try(hero, "get_origin")
  if not o then
    return nil
  end

  local down = math.sin(math.rad(DIVE_MIN_PITCH))
  if dive and f.z > -down then
    local flat = sqrt(f.x * f.x + f.y * f.y)
    -- his body's facing has no pitch, so how steeply he aims isn't known
    if dive ~= "clamp" or flat < 0.01 or src:find("body", 1, true) then
      return nil
    end

    local c = math.cos(math.rad(DIVE_MIN_PITCH)) / flat
    f = Vector(f.x * c, f.y * c, -down)
  end

  local eye = raise(o, dive == "clamp" and DIVE_FROM or CFG.HEAD)
  local to = along(eye, f, spell.aim_land * M)
  local frac = trace_frac(eye, to, hero)
  if not frac or frac >= 1 then
    return nil
  end

  return lerp(eye, to, frac, 4)
end

-- `steer` (Living Ink): velocity at `speed` from `p` toward where its caster's aim meets a wall,
-- or `reach` along it; nil if unreadable or already there. Walls only, or aimed at you it stops
-- on you. `level` (a shot rolling on the floor) turns with her yaw alone.
local function steer_vel(hero, p, speed, reach, level)
  local f = speed and valid(hero) and U.aim_dir(hero)
  local o = f and try(hero, "get_origin")
  if not o then
    return nil
  end

  if level then
    local flat = sqrt(f.x * f.x + f.y * f.y)
    if flat < 0.01 then
      return nil
    end

    f = Vector(f.x / flat, f.y / flat, 0)
  end

  local eye = raise(o, CFG.HEAD)
  local to = along(eye, f, reach)
  local spot = lerp(eye, to, trace_frac(eye, to, hero, true) or 1)
  local dx = spot.x - p.x
  local dy = spot.y - p.y
  local dz = spot.z - p.z
  local n = sqrt(dx * dx + dy * dy + dz * dz)
  if n < M then
    return nil
  end

  return Vector(dx / n * speed, dy / n * speed, dz / n * speed)
end

-- `dive_speed` (Ground Strike): where a hero driving himself down his aim lands, from his feet
-- at least `dive_pitch` deg down and at most `aim_land` m. Also his flat facing and the
-- distance to go.
local function dive_land(hero, spell)
  local f = U.aim_dir(hero)
  local o = try(hero, "get_origin")
  local flat = f and sqrt(f.x * f.x + f.y * f.y)
  if not (o and flat and flat > 1e-3) then
    return nil
  end

  local aimed_down = math.asin(math.max(-1, math.min(1, -f.z)))
  local p = math.max(aimed_down, math.rad(spell.dive_pitch or 0))
  local reach = spell.aim_land * M
  -- just over the floor, so on the ground it meets it at once
  local from = raise(o, 4)
  local to = Vector(
    from.x + math.cos(p) * f.x / flat * reach,
    from.y + math.cos(p) * f.y / flat * reach,
    from.z - math.sin(p) * reach)

  local frac = trace_frac(from, to, hero) or 1
  return lerp(from, to, frac), math.atan(f.y, f.x), reach * frac
end

-- 1000 u/s along `ent`'s aim, level; with `climbs` it follows an upward aim (never down)
local function flat_aim(ent, climbs)
  local f = U.aim_dir(ent)
  local flat = f and sqrt(f.x * f.x + f.y * f.y)
  if not (flat and flat > 0.01) then
    return nil
  end

  local up = climbs and math.max(0, f.z) / flat * 1000 or 0
  return Vector(f.x / flat * 1000, f.y / flat * 1000, up)
end

return {
  len = len,
  dist = dist,
  dist2 = dist2,
  lerp = lerp,
  raise = raise,
  along = along,
  trace_frac = trace_frac,
  ground_below = ground_below,
  gravity_of = gravity_of,
  diving = diving,
  predict_arc = predict_arc,
  bounce_on = bounce_on,
  predict_line = predict_line,
  aim_spot = aim_spot,
  steer_vel = steer_vel,
  dive_land = dive_land,
  flat_aim = flat_aim,
}
