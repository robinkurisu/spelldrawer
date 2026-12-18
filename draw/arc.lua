-- "arc" spells: a lob's or leap's glowing path, cut where it bursts on a hero in its way, and the
-- landing marker where it comes down, timed by its fuse or its flight.

local U = require("utils.all")
local ui, debugging = require("menu.controls").ui, require("menu.controls").debugging

local CFG = U.CFG
local S = U.state
local try = U.try
local valid = U.valid

local paths = require("draw.common").paths
local duration = require("draw.common").duration
local project = require("draw.shapes").project
local rgba = require("draw.shapes").rgba
local weight = require("draw.shapes").weight
local draw_marker = require("draw.marker").draw_marker
local draw_wave = require("draw.marker").draw_wave

local FLOW_SPEED = 0.8 -- arc dots, path lengths per second
local FLOW_DOTS = 3 -- dots flowing along a path at once
-- A hero's body, for where a lob bursts on him (Frost Grenade, measured in Debug Mode's sandbox):
-- ARC_BODY round up to ARC_SHOULDER over his feet, ARC_HEAD round above that, up to ARC_TOP.
-- shortcut: measured on one hero; a much smaller or taller hero is off by his size. Right over your
-- head no width tells a hit from a miss, so those are all parried, a wasted parry costing ~1 s
local ARC_BODY = 28 -- 0.71 m
local ARC_SHOULDER = 92 -- 2.34 m
local ARC_HEAD = 16 -- 0.41 m
local ARC_TOP = 110 -- 2.79 m

-- a glowing flight path that strengthens toward its end, with dots flowing along it
local function draw_path(path, color, i0, i1)
  i0 = i0 or 1
  i1 = i1 or #path
  local n = i1 - i0 + 1
  if n < 2 then
    return
  end

  local pts = {}
  for i = 1, n do
    pts[i] = project(path[i0 + i - 1]) or false
  end

  for i = 2, n do
    local a, b = pts[i - 1], pts[i]
    if a and b then
      local k = i / n
      Render.Line(a, b, rgba(color, 50 * k), 7 * weight())
      Render.Line(a, b, rgba(color, 90 + 140 * k), 2 * weight())
    end
  end

  for j = 0, FLOW_DOTS - 1 do
    local u = ((S.rt * FLOW_SPEED + j / FLOW_DOTS) % 1) * (n - 1)
    local i, f = math.floor(u) + 1, u % 1
    local a, b = pts[i], pts[i + 1]
    -- between path points, so the dots glide even along a path with few points
    local sp = a and b and Vec2(a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f) or a
    if sp then
      Render.FilledCircle(sp, 6, rgba(color, 70))
      Render.FilledCircle(sp, 2.5, rgba(color, 255))
    end
  end
end

-- where path segment a-b passes through the body of a hero standing at `q` (`r` round him, feet to
-- head, for a spell with `contact`; else the ARC_* body): the point on it over his feet, or nil
local function body_hit(a, b, q, r)
  local ex, ey = b.x - a.x, b.y - a.y
  local len2 = ex * ex + ey * ey
  local t = len2 > 0 and math.max(0, math.min(1, ((q.x - a.x) * ex + (q.y - a.y) * ey) / len2)) or 0
  local px, py, dz = a.x + ex * t, a.y + ey * t, a.z + (b.z - a.z) * t - q.z
  local w = r or (dz <= ARC_SHOULDER and ARC_BODY or ARC_HEAD)
  local top = r and CFG.HEAD + r or ARC_TOP
  if (px - q.x) ^ 2 + (py - q.y) ^ 2 <= w * w and dz >= 0 and dz <= top then
    return Vector(px, py, q.z)
  end

  return nil
end

-- A lob that bursts on the first hero it meets (`blocked_by` on an "arc" shot: Frost Grenade): from
-- path point `k` on, the first stretch that passes through a hero's body, you always, the others
-- with Unit Collision on. Read each frame where the heroes stand now: step off its arc and it flies
-- on. Returns that point's index, the hero's feet under where it meets him and whether he is you;
-- or nil when it reaches the ground.
local function arc_cut(rec, owner, spell, k)
  local r = spell.contact and spell.contact * CFG.UNITS_PER_M
  local feet = {}
  local me_at = S.me and try(S.me, "get_origin")
  if me_at then
    feet[1] = me_at
  end

  if ui.sp_collide and ui.sp_collide:Get() then
    for _, u in ipairs(U.blockers(owner, spell.blocked_by, debugging())) do
      feet[#feet + 1] = try(u.e, "get_origin")
    end
  end

  local path = rec.path
  for i = k + 1, #path do
    for _, q in ipairs(feet) do
      local hit = body_hit(path[i - 1], path[i], q, r)
      if hit then
        return i, hit, q == me_at
      end
    end
  end

  return nil
end

-- `land_window`: whether it is too early to draw a dive's own landing: more than `land_window` of
-- flight left (a path point is ARC_DT of flight), or a dive timed from its start (`dive_delay`),
-- which keeps its aimed spot to the end
local function too_early(rec, spell)
  if not rec.path then
    return true
  end

  return (#rec.path - 1) * CFG.ARC_DT > spell.land_window or rec.aim_spot and spell.dive_delay
end

-- What is still to fly of the arc, cut where it bursts on a hero in its way (`blocked_by`): its
-- path and index slice (i0..i1), where it lands and when, whether it bursts on a hero, and
-- whether that hero is you.
local function still_to_fly(rec, owner, spell)
  local path, land, lands_at = rec.path, rec.land or rec.warning, rec.lands_at

  -- a lob fired as a bullet keeps its whole arc: only what is still to fly, a point every ARC_DT
  if rec.shot and path then
    local k = math.min(#path, math.floor((S.now - rec.first) / CFG.ARC_DT) + 1)
    local i, at, hit_me
    if spell.blocked_by then
      i, at, hit_me = arc_cut(rec, owner, spell, k)
    end

    if i then
      land, lands_at = at, rec.first + (i - 1) * CFG.ARC_DT
    end

    return path, k, i or #path, land, lands_at, i ~= nil, hit_me
  end

  -- a grenade followed in flight (Consecrating Grenade), its path from now
  if path and spell.blocked_by and not rec.mod then
    local i, at, hit_me = arc_cut(rec, owner, spell, 1)
    if i then
      return path, 1, i, at, S.now + (i - 1) * CFG.ARC_DT, true, hit_me
    end
  end

  return path, 1, path and #path or 0, land, lands_at, nil, nil
end

-- an area the ability places `ahead` in front of him, not where he comes down: flat along his aim
-- shortcut: keeps the floor height under him, so a curb or ramp ahead is off by its height
local function ahead_of_aim(rec, owner, spell, land)
  local hero = rec.caster or rec.landing_ent
  local f = (spell.ahead_prop or spell.ahead) and valid(hero) and U.aim_dir(hero)
  local flat = f and math.sqrt(f.x * f.x + f.y * f.y)
  if not (flat and flat > 0.01) then
    return land
  end

  local d = U.ability_value(owner, spell, spell.ahead_prop, spell.ahead or 0)
  return Vector(land.x + f.x / flat * d, land.y + f.y / flat * d, land.z)
end

-- When the arc's area goes off: `dur` after first seen when it has a fuse, else when it lands
-- (`lands_at` from detect, kept with its path, else the path's end). A bomb that arms on landing
-- (`arm`) blows that long after; one that bursts on a hero at once, or (`hit_arm`) its arm time
-- after. nil for a trap that lies there (`untimed`).
local function arc_fires(rec, owner, spell, dur, lands_at, burst)
  local fires = dur and rec.first + dur or lands_at
    or rec.path and S.now + (#rec.path - 1) * CFG.ARC_DT
  local arm = (spell.arm_prop or spell.arm)
    and (U.ability_number(owner, spell, spell.arm_prop) or spell.arm)
  if type(arm) == "table" then
    arm = arm[math.min(#arm, rec.hops or 1)] -- a fuse per landing (Scrap Grenade)
  end

  local lands = lands_at or fires
  if burst then
    fires = lands_at + (spell.hit_arm and arm or 0)
  elseif arm and lands then
    fires = lands + arm
  end

  if spell.untimed then
    fires = nil
  end

  return fires
end

-- "arc" spells: the lob's or leap's path, and the landing marker where it comes down.
local function draw_arc(rec, owner, spell, color)
  -- a flight drawn only as he dives: nothing without the dive's path
  if spell.dive_min_speed and not rec.path then
    return
  end

  if spell.land_window and too_early(rec, spell) then
    -- held back, as the flight's own guess misses this early; but it comes down where the caster
    -- aims at the ground (`aim_land`), so that spot is marked meanwhile, timed if known
    if rec.aim_spot then
      draw_marker(rec.aim_spot, owner, spell, color, rec.aim_at, rec.first, nil,
        spell.aim_pad and spell.aim_pad * CFG.UNITS_PER_M)
    end

    return
  end

  -- a delayed blast whose tell outlives it: only until it goes off, plus the usual grace
  local dur = duration(owner, spell)
  if dur and S.now - rec.first > dur + CFG.TAIL_GRACE then
    return draw_wave(rec, owner, spell, color)
  end

  local path, i0, i1, land, lands_at, burst, hit_me = still_to_fly(rec, owner, spell)
  if paths() and path then
    draw_path(path, color, i0, i1)
  end

  if land then
    land = ahead_of_aim(rec, owner, spell, land)
  end

  local fires = arc_fires(rec, owner, spell, dur, lands_at, burst)
  -- once it has gone off it is no area, though its group is kept a while (CLEAR_DELAY)
  if rec.shot and fires and S.now > fires + CFG.TAIL_GRACE then
    return
  end

  if not land then
    return
  end

  -- on you, a grenade that blows only on what it touches (`contact`) is dodged by stepping off its
  -- way: it flies on past you. An area its tell sizes (`radius_cp`) takes that size
  local r = burst and hit_me and spell.contact and spell.contact * CFG.UNITS_PER_M or rec.cp_radius
  draw_marker(land, owner, spell, color, fires, rec.first, r)
  if fires and (spell.wave_radius_prop or spell.wave_radius) then
    rec.wave = { x = land.x, y = land.y, z = land.z, at = fires + spell.wave_time }
    draw_wave(rec, owner, spell, color)
  end
end

return {
  draw_arc = draw_arc,
}
