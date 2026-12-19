-- "arc" spells: a lob's or leap's glowing path, cut where it bursts on a hero in its way, and the
-- landing marker where it comes down, timed by its fuse or its flight.

local U = require("utils.all")
local menu = require("menu.controls")
local C = require("draw.common")
local D = require("draw.shapes")

local CFG, S, try, valid = U.CFG, U.state, U.try, U.valid
local ui, debugging = menu.ui, menu.debugging
local WHITE = D.WHITE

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
local function draw_path(path, i0, i1)
  local n = i1 - i0 + 1
  if n < 2 then return end

  local pts = {}
  for i = 1, n do
    pts[i] = D.project(path[i0 + i - 1]) or false
  end

  for i = 2, n do
    local k = i / n
    D.line(pts[i - 1], pts[i], D.rgba(WHITE, 50 * k), 7)
    D.line(pts[i - 1], pts[i], D.rgba(WHITE, 90 + 140 * k), 2)
  end

  for j = 0, FLOW_DOTS - 1 do
    local u = ((S.rt * FLOW_SPEED + j / FLOW_DOTS) % 1) * (n - 1)
    local i, f = math.floor(u) + 1, u % 1
    local a, b = pts[i], pts[i + 1]
    -- between path points, so the dots glide even along a path with few points
    local sp = a and b and Vec2(a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f) or a
    if sp then
      Render.FilledCircle(sp, 6, D.rgba(WHITE, 70))
      Render.FilledCircle(sp, 2.5, D.rgba(WHITE, 255))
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

-- What is still to fly of the arc, cut where it bursts on a hero in its way (`blocked_by`): its
-- path and index slice (i0..i1), where it lands and when, whether it bursts on a hero, and
-- whether that hero is you.
local function still_to_fly(rec, owner, spell)
  local path, land, lands_at = rec.path, rec.land or rec.warning, rec.lands_at
  if not path then return nil, 1, 0, land, lands_at end

  local i0 = rec.shot and math.min(#path, math.floor((S.now - rec.first) / CFG.ARC_DT) + 1) or 1
  local i1, burst, hit_me = #path, nil, nil
  if spell.blocked_by and (rec.shot or not rec.mod) then
    local i, at, me = arc_cut(rec, owner, spell, i0)
    if i then
      i1, land, lands_at, burst, hit_me = i, at, (rec.shot and rec.first or S.now) + (i - 1) * CFG.ARC_DT, true, me
    end
  end

  return path, i0, i1, land, lands_at, burst, hit_me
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

-- A shockwave rolling out from where it landed (`wave_radius`), kept up after the tell is gone.
local function draw_wave(rec, owner, spell)
  local w = rec.view and rec.view.wave
  if not w or S.now > w.at + CFG.TAIL_GRACE then return end

  local r = U.ability_value(owner, spell, spell.wave_radius_prop, spell.wave_radius)
  C.zone({ kind = "circle", x = w.x, y = w.y, z = w.z, r = r, at = w.at, grow = r / spell.wave_time }, spell)
  if C.areas() then
    C.queue(spell, function() D.world_ring(w, r, D.rgba(WHITE, 200), 2, 64) end)
  end
end

-- "arc" spells: the lob's or leap's path, and the landing marker where it comes down.
local function draw_arc(rec, owner, spell)
  if spell.dive_min_speed and not rec.path then return end

  if spell.land_window and (not rec.path or (#rec.path - 1) * CFG.ARC_DT > spell.land_window
    or rec.aim_spot and spell.dive_delay) then
    if rec.aim_spot then
      C.draw_marker(rec.aim_spot, owner, spell, rec.aim_at, rec.first, nil,
        spell.aim_pad and spell.aim_pad * CFG.UNITS_PER_M)
    end

    return
  end

  local dur = C.duration(owner, spell)
  if dur and S.now - rec.first > dur + CFG.TAIL_GRACE then
    return draw_wave(rec, owner, spell)
  end

  local path, i0, i1, land, lands_at, burst, hit_me = still_to_fly(rec, owner, spell)
  if C.paths() and path then
    C.queue(spell, function() draw_path(path, i0, i1) end)
  end

  local fires = arc_fires(rec, owner, spell, dur, lands_at, burst)
  if not land or rec.shot and fires and S.now > fires + CFG.TAIL_GRACE then return end

  land = ahead_of_aim(rec, owner, spell, land)
  local r = burst and hit_me and spell.contact and spell.contact * CFG.UNITS_PER_M or rec.cp_radius
  C.draw_marker(land, owner, spell, fires, rec.first, r)
  if fires and (spell.wave_radius_prop or spell.wave_radius) then
    C.view(rec).wave = { x = land.x, y = land.y, z = land.z, at = fires + spell.wave_time }
    draw_wave(rec, owner, spell)
  end
end

return {
  draw_arc = draw_arc,
  draw_wave = draw_wave,
}
