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
local ARC_UP = 2 * M -- how far above where an arc is traced from a wall trace waits: nothing plausibly in the way up there
local ARC_WAIT = 15 -- arc points a waiting trace covers at most, so the chord a hit lands on stays short
local LINE_STEPS = 24 -- lane segments, so a partly off-screen lane still draws

-- whether the engine lets a Vector's fields be written: probed once, so a rebuilt path can reuse
-- its points instead of making a new one a step (~250 an arc). Two are made and only one written,
-- so a write that reached them both would show here
local WRITES_VECTORS = false
do
  local ok, wrote = pcall(function()
    local a, b = Vector(1, 2, 3), Vector(1, 2, 3)
    a.x, a.y, a.z = 7, 8, 9
    return a.x == 7 and a.y == 8 and a.z == 9 and b.x == 1 and b.y == 2 and b.z == 3
  end)
  WRITES_VECTORS = ok and wrote == true
end

-- the points a rebuilt path holds past its length: the stale tail is nilled against this, so
-- #path stays the path's flight time
local path_len = setmetatable({}, { __mode = "k" })

-- drops the stale points a rebuilt path holds past `n` and notes its length
local function trim(path, n)
  for k = path_len[path] or 0, n + 1, -1 do
    path[k] = nil
  end

  path_len[path] = n
end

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

-- `p` moved `k` times `dir`
local function along(p, dir, k)
  return Vector(p.x + dir.x * k, p.y + dir.y * k, p.z + dir.z * k)
end

-- how much of `from`->`to` a trace clears (1: nothing hit; nil: the trace failed), and the trace
local function trace_frac(from, to, ignore, walls_only)
  local tr = trace_line(from, to, ignore, walls_only)
  local frac = tr and field(tr, "fraction")
  if type(frac) ~= "number" then
    return nil, tr
  end

  return frac, tr
end

-- the server's gravity, or CFG.GRAVITY_FALLBACK when it doesn't read
local function gravity()
  local ok, g = pcall(function() return convar.sv_gravity:float() end)
  if ok and type(g) == "number" and g > 0 then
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
-- the points past the hit go, so the path's length stays its flight time. `n` is the path's
-- length: the chord a hit lands on may span more than ARC_STRIDE points, where a trace waited
local function end_at_hit(path, from, to, from_n, frac, n)
  local hit = lerp(from, to, frac, 4)
  for k = n, from_n + math.floor(frac * (n - from_n)) + 1, -1 do
    path[k] = nil
  end

  table.insert(path, hit)
  return hit, path
end

-- "arc" motion from `o` at `v`: where it lands and its path, one point per CFG.ARC_DT, so the
-- path's length is its flight time. nil if it never lands. `ignore`: the projectile itself.
-- `buf`: a path to rebuild instead of a new one — a sample's, handed over with its other one so
-- the path being drawn is never the one being written, and one that finds no landing leaves the
-- last path up
local function predict_arc(o, v, spell, ignore, buf)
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
  local z0 = o.z
  local vz = v.z
  local path = buf or {}
  local pos = WRITES_VECTORS and path[1]
  if pos then
    pos.x, pos.y, pos.z = o.x, o.y, o.z
  else
    pos = Vector(o.x, o.y, o.z)
  end

  path[1] = pos
  local from = pos
  local from_n = 1
  local n = 1
  local waited = 0 -- points of chord the last wall trace has covered

  for i = 1, 250 do
    local x = pos.x + v.x * dt
    local y = pos.y + v.y * dt
    local z = pos.z + vz * dt + 0.5 * g * dt * dt
    local p = WRITES_VECTORS and path[i + 1]
    if p then
      p.x, p.y, p.z = x, y, z
      pos = p
    else
      pos = Vector(x, y, z)
    end

    n = i + 1
    path[n] = pos
    vz = vz + g * dt

    -- one wall trace per ARC_STRIDE points along their chord: the arc sags ~1 unit off it. High
    -- above where the arc is traced from, nothing plausibly in the way: the trace waits, over at
    -- most ARC_WAIT points of chord, and the next one covers the wait — the hit still lands on
    -- the chord, and its time is still the path's length
    if i % ARC_STRIDE == 0 then
      if waited < ARC_WAIT and from.z > z0 + ARC_UP and pos.z > z0 + ARC_UP then
        waited = waited + ARC_STRIDE
      else
        waited = 0
        local frac = trace_frac(from, pos, ignore)
        if frac and frac < 1 then
          trim(path, n)
          local hit, hit_path = end_at_hit(path, from, pos, from_n, frac, n)
          trim(hit_path, #hit_path)
          return hit, hit_path
        end

        if pos.z < -12000 then
          trim(path, n)
          return nil
        end

        from = pos
        from_n = n
      end
    end
  end

  trim(path, n)
  return nil
end

-- `bounce` (Consecrating Grenade): its fuse (`arm`) runs from its first touch while it bounces
-- on, keeping its ground speed and turning its fall up at `bounce` of itself. `path` (from
-- predict_arc) runs to the next touch, `v` is its velocity now, `left` the seconds to the blast.
-- Returns where it blows and its path up to there.
-- shortcut: every touch is taken for the floor, so a wall sends it on instead of back
local hop = {} -- the next hop's path: rebuilt per hop, its points copied onto the blast's path
local function bounce_on(path, v, left, spell, ignore)
  local dt = CFG.ARC_DT
  local g = gravity_of(spell)
  local from = 1 -- the path point this hop left from

  for _ = 1, 4 do
    if (#path - 1) * dt >= left then
      break
    end

    v = Vector(v.x, v.y, -(v.z + g * (#path - from) * dt) * spell.bounce)
    local ok, land, more = pcall(predict_arc, path[#path], v, spell, ignore, hop)
    if not (ok and land) then
      break
    end

    from = #path
    for k = 2, #more do
      table.insert(path, more[k])
    end
  end

  trim(path, #path)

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

-- LINE_STEPS + 1 points from `a` to `b`, to draw a lane by
local function line_path(a, b)
  local path = {}
  for i = 0, LINE_STEPS do
    path[i + 1] = lerp(a, b, i / LINE_STEPS)
  end

  return path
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
    return e, line_path(from, e)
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

  return e, line_path(from, e)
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
  gravity_of = gravity_of,
  diving = diving,
  predict_arc = predict_arc,
  bounce_on = bounce_on,
  line_path = line_path,
  predict_line = predict_line,
  aim_spot = aim_spot,
  steer_vel = steer_vel,
  dive_land = dive_land,
  flat_aim = flat_aim,
}
