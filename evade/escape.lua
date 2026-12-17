-- The ways out of the areas you stand in: how long a walk takes to leave each before it hits; a
-- dash in one of the 8 key directions; your hero's escape spell cast at a clear spot (planned here,
-- and pressed here too, aimed silently).

local U = require("utils.all")
local ui, debugging = require("menu.controls").ui, require("menu.controls").debugging

local CFG = U.CFG
local S = U.state
local abs = math.abs
local sqrt = math.sqrt
local pi = math.pi

local CELL = require("evade.common").CELL
local KNEE = require("evade.common").KNEE
local HULL = require("evade.common").HULL
local tuning = require("evade.common").tuning
local frame = require("evade.common").frame
local secs = require("evade.common").secs
local fraction = require("evade.common").fraction
local inside = require("evade.zones").inside
local reach_over = require("evade.zones").reach_over
local danger = require("evade.zones").danger
local answers = require("evade.zones").answers
local use_floor = require("evade.common").use_floor
local use_off = require("evade.common").use_off
local time_left = require("evade.zones").time_left
local camera_yaw = require("evade.hero").camera_yaw
local stat = require("evade.hero").stat
local speed_stat = require("evade.hero").speed_stat
local pinned = require("evade.hero").pinned
local airborne = require("evade.hero").airborne
local CLICK_KEY = require("evade.keys").CLICK_KEY
local hazard = require("evade.hazards").hazard
local spot_score = require("evade.hazards").spot_score
local around = require("evade.hazards").around
local floor_at = require("evade.search").floor_at
local counter_down = require("evade.parry").counter_down
local may_release = require("evade.casting").may_release

local DASH_DIST = 5 -- meters of a ground dash, when its stats don't read
local DASH_TIME = 0.25 -- seconds of it
local AIR_DASH_DIST = 8 -- meters of an air dash (hero_base EAirDashDistanceInMeters)
local AIR_DASH_TIME = 0.47 -- seconds of it (EAirDashDuration)
local DASH_MIN = 0.5 -- share of a dash's length a wall may leave of it; cut shorter, it isn't taken
local DASH_SLACK = 0.12 -- seconds a dash must beat the hit by for the weights to pick it
local CUT = 1e9 -- added to the score of a dash a wall cuts short: past any score, so a whole one comes first
local TIGHT = 1e6 -- added to one that doesn't beat the hit by DASH_SLACK: past any score and under CUT
local BLINK_MIN_DIRS = 16 -- ways round you an escape spell's spot is looked for at least
local BLINK_MAX_DIRS = 40 -- ... and at most, for long ranges (about 2 m apart at the cap)
local BLINK_ARC = 2 * CFG.UNITS_PER_M -- units between sampled spots round a ring
local BLINK_RADII = { 0.4, 0.7, 1.0 } -- shares of an aimed blink's reach to sample
local ROOM_TRACE = 20 -- meters the trace over your head runs: past any height Flight needs
local ROOM_SLACK = 0.5 -- meters of ceiling Flight needs past the height it climbs to: a hook it
                       -- cleared by a hair under a doorway's lintel still had you (2026-12-03)

-- a path's length on the map
local function path_length(path)
  local len = 0
  for i = 2, #path do
    len = len + sqrt((path[i].x - path[i - 1].x) ^ 2 + (path[i].y - path[i - 1].y) ^ 2)
  end

  return len
end

-- How far along `pts` you are out of area `zn` for good: 0 when never in it, nil when still in
-- it at the path's end (never got out). Each leg in 5 unit steps: held to the cell centres, a
-- walk left an area up to a cell late.
local function exit_along(zn, pts)
  local d, exit, pending = 0, 0, false
  for i, p in ipairs(pts) do
    if i == 1 then
      if inside(zn, p.x, p.y, p.z) then
        pending = true
      end
    else
      local q = pts[i - 1]
      local leg = sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2)
      local n = math.max(1, math.ceil(leg / 5))
      for s = 1, n do
        local f = s / n
        if inside(zn, q.x + (p.x - q.x) * f, q.y + (p.y - q.y) * f,
          q.z + (p.z - q.z) * f) then
          pending = true
        elseif pending then
          exit, pending = d + leg * f, false
        end
      end

      d = d + leg
    end
  end

  -- still inside at the end: never out for good, not out at the path's end
  if pending then
    return nil
  end

  return exit
end

-- Moving from `o` along `pts` (o first) at `v` units/s, `react` (and `delay`, an ability dash's cast
-- delay) from now: the seconds until you are out of every area for good; whether each one is left
-- before it hits, each by its own time, not the soonest (a wave, `grow`, is left by the time it is
-- at its edge); and the least any hit is beaten by (huge if none says when).
local function way_out(o, pts, v, delay)
  local react = tuning.react + (delay or 0)
  local out, gain, fail = react, false, false
  local slack = math.huge
  for _, zn in ipairs(frame.zones) do
    local exit = exit_along(zn, pts)
    if exit == nil then
      -- the path ends inside this area: it never gets out of it
      out, fail, slack = math.huge, true, -math.huge
    elseif exit > 0 then
      local deadline, skip = nil, false
      if zn.grow and zn.grow > 0 then
        deadline = zn.at and zn.at - S.now
      else
        local t = time_left(zn, o)
        if t == false then
          skip = true
        else
          deadline = t
        end
      end

      if not skip then
        local time = react + exit / v
        out = math.max(out, time)
        -- A past deadline (`t < 0`) is a live area with no hit left to meet, not a failure: you
        -- still have to exit it, but any exit counts and no slack is charged against it.
        local due = deadline and deadline >= 0 and deadline
        if not due or time <= due then
          gain = true
        else
          fail = true
        end

        if due then
          slack = math.min(slack, due - time)
        end
      end
    end
  end

  return out, gain and not fail, slack
end

-- the way from `o` straight to (x, y) in 5 unit steps, counted back from its end
local function straight(o, x, y)
  local dx, dy = x - o.x, y - o.y
  local len = sqrt(dx * dx + dy * dy)
  local pts = { o }
  if len < 1 then
    return pts
  end

  for s = len % 5, len + 0.01, 5 do
    table.insert(pts, { x = o.x + dx / len * s, y = o.y + dy / len * s, z = o.z })
  end

  return pts
end

-- your dash as your stats say: its length, how long it lasts (~0.7 s, but you are out as soon as
-- you cross the edge), and its speed; the air dash in the air
local function dash_stats(air)
  local dist = (air and stat("EAirDashDistanceInMeters", AIR_DASH_DIST)
    or stat("EGroundDashDistanceInMeters", DASH_DIST)) * CFG.UNITS_PER_M
  local dur = air and stat("EAirDashDuration", AIR_DASH_TIME)
    or stat("EGroundDashDuration", DASH_TIME)
  local v = stat("EDashSpeedInMeters", nil) and speed_stat("EDashSpeedInMeters", 0) or dist / dur
  return dist, dur, v
end

-- how much of a dash along (ux, uy) is clear: three traces, your middle and HULL to each side, as
-- one down the middle passes a corner you'd clip
local function dash_clear(o, ux, uy, dist)
  local f = 1
  for side = -1, 1 do
    local sx, sy = o.x - uy * HULL * side, o.y + ux * HULL * side
    local from = Vector(sx, sy, o.z + KNEE)
    local to = Vector(sx + ux * dist, sy + uy * dist, o.z + KNEE)
    f = math.min(f, fraction(from, to))
  end

  return f
end

-- Angles round a ring `dist` out: tighter on longer rings, but bounded both ways.
local function dirs_for(dist)
  local n = math.ceil(2 * pi * dist / BLINK_ARC)
  return math.max(BLINK_MIN_DIRS, math.min(BLINK_MAX_DIRS, n))
end

-- Distances to sample for an aimed blink: outer reach, then inner safe spots. Bounded below by
-- the body plus safety margin so a sample isn't on top of you.
local function blink_radii(dist)
  local min_dist = HULL + tuning.margin
  if dist <= min_dist then
    return { dist }
  end

  local out = {}
  for _, share in ipairs(BLINK_RADII) do
    local d = dist * share
    if d >= min_dist and (#out == 0 or abs(d - out[#out]) > 1) then
      out[#out + 1] = d
    end
  end

  if #out == 0 or abs(out[#out] - dist) > 1 then
    out[#out + 1] = dist
  end

  return out
end

-- Weighs the dash at angle `a` into `c`, the candidates so far: one late (out after its hit), one
-- ending in a hazard, and those clear (the best by spot_score, and the one out soonest). A dash a
-- wall cuts short at all comes after every one that runs its length; one out with under DASH_SLACK
-- to spare isn't the weights' to pick, the soonest out first; of equals, the one ending nearest
-- `goal`. `delay`: an ability dash's cast delay.
local function weigh_dash(c, o, a, goal, dist, dur, v, air, delay)
  local ux, uy = math.cos(a), math.sin(a)
  local f = dash_clear(o, ux, uy, dist)
  local len = f >= 1 and dist or math.max(0, f * dist - CELL / 2) -- stopped short of a wall
  local x, y = o.x + ux * len, o.y + uy * len
  -- a dash a wall cuts under DASH_MIN of its length is one into the wall: not taken. In the air it
  -- is level at your height (the air dash holds you up while it lasts)
  local z = len >= dist * DASH_MIN and (air and o.z or floor_at(x, y, o.z))
  if not z or danger(x, y, z) then
    return
  end

  local time, ok, slack = way_out(o, straight(o, x, y), v, delay)
  local cut = f < 1 and CUT or 0
  local spot = { x = x, y = y, z = z, time = time, dur = dur, v = v, air = air }
  if not ok then
    if not c.late or time < c.late then
      spot.late = true
      c.late, c.late_best = time, spot
    end

    return
  end

  local h = hazard(x, y)
  if h > 0 then
    -- by a turret or enemy hero: only if no dash ends clear of them
    if not c.risky_h or h < c.risky_h then
      spot.haz = h
      c.risky, c.risky_h = spot, h
    end

    return
  end

  -- `soon`: the one out soonest, to set the one taken against (Debug Mode)
  if not c.soon_t or time + cut < c.soon_t then
    c.soon, c.soon_t = spot, time + cut
  end

  local tie = 0.001 * (goal and sqrt((x - goal.x) ^ 2 + (y - goal.y) ^ 2) or -len)
  local d
  if slack < DASH_SLACK then
    d = cut + TIGHT + time
  else
    -- cover is non-negative: skip its traces for any spot whose base score can't beat `c.best_d`
    local bound = c.best_d and c.best_d - cut - tie or nil
    d = cut + spot_score({ x = x, y = y, z = z }, bound) + tie
  end

  if not c.best_d or d < c.best_d then
    c.best, c.best_d = spot, d
  end
end

-- A dash that gets you clear in time: of the 8 key directions round the camera, cut short at a
-- wall, the best ending outside every area and crossing out of each before it hits; else nil and
-- why not.
local function dash_out(o, _, goal)
  goal = around.toward or goal -- Aggressive Dodge: of equals, the dash ending nearest him
  local h = pinned()
  if h then
    return nil, "you are " .. h
  end

  local ok, stamina = pcall(HERO_LIB.get_stamina, S.me)
  if ok and tonumber(stamina) and tonumber(stamina) < 1 then
    return nil, "no stamina"
  end

  local air = airborne()
  local dist, dur, v = dash_stats(air)
  local yaw = math.rad(camera_yaw() or 0)
  local c = {}
  for k = 0, 7 do
    weigh_dash(c, o, yaw + k * pi / 4, goal, dist, dur, v, air)
  end

  if c.best then
    c.best.over = c.soon ~= c.best and c.soon or nil
    return c.best
  end

  if c.risky then
    return c.risky
  end

  -- a parry holding off an area that will take you when it ends: the soonest dash out goes even if
  -- it may be late, as standing there is sure to be caught
  if c.late_best and frame.shielded then
    return c.late_best
  end

  local kind = air and "air dash" or "dash"
  if c.late then
    return nil, ("a%s %s gets out in %.2f s at the soonest"):format(air and "n" or "", kind, c.late)
  end

  return nil, ("no %.1f m %s ends clear of it"):format(dist / CFG.UNITS_PER_M, kind)
end

-- whether the game holds ability `ab` back for a cast of yours (not its cooldown)
local function busy(ab)
  local states = Enum and Enum.AbilityExecuteState
  return states ~= nil and U.try(ab, "can_be_executed") == states.BUSY
end

-- why an escape spell can't go now: set to Off in its card, or not ready (in Debug Mode, with
-- every reading of it, to tell a cooldown from a
-- wrong reading); nil when it can
local function spell_unready(sp, ab)
  if use_off(sp) then
    return sp.name .. " off"
  end

  local okr, ready = pcall(HERO_LIB.is_ability_ready, ab)
  if okr and ready == true then
    return nil
  end

  -- busy only with your own cast (Power Slash's charge greys your other spells, and so does its
  -- slash after the let-go): Release Spells ends it, and cast() presses once it is free
  if busy(ab) and may_release() then
    return nil
  end

  if not debugging() then
    return sp.name .. " not ready"
  end

  local readings = select(2, counter_down(ab))
  local found_as = tostring(U.try(ab, "get_name"))
  return ("%s not ready (%s, found as %s)"):format(sp.name, readings, found_as)
end

-- Why an escape spell is kept for worse: it goes only against spells ticked in its list (Items for
-- an item, Escapes for your hero's own),
-- of its Use On danger floor or worse (an area you stand in, or `targeted`, a spell cast at you),
-- and one with `cc` (Unstoppable) only against spells that stun, sleep, root, silence or disarm.
-- Timed to the hit `t`, a spell landing after its flight (`dur`) doesn't count.
-- nil when it may go.
local function kept_for_worse(sp, o, targeted, t)
  local floor = use_floor(sp)
  if answers(o, targeted, sp.item and "items" or "escape", floor, sp.cc, t, sp.dur) then
    return nil
  end

  if not floor and not sp.cc then
    return ("%s kept: unticked in the %s list"):format(sp.name, sp.item and "Items" or "Escapes")
  end

  return ("%s kept for %s%sspells"):format(sp.name, floor and ("danger %d+ "):format(floor) or "",
    sp.cc and "crowd control " or "")
end

-- one that blocks (`block`) is cast where you stand, if the soonest hit `t` has a time and comes
-- after its cast (and your wind-up's let go)
local function block_spot(sp, o, t)
  if not t then
    return nil, "no hit time for " .. sp.name
  end

  if t < sp.cast + frame.wind then
    return nil, "too late for " .. sp.name
  end

  return {
    x = o.x, y = o.y, z = o.z,
    key = sp.key,
    name = sp.name,
    cast = sp.cast,
    dur = sp.dur,
    block = true,
    up = sp.up,
    cc = sp.cc,
    shield = sp.shield,
    self = sp.self,
  }
end

-- Why a flight would come too late (an area you stand in, or a spell cast at you, hits before it
-- starts), or there is nothing left to fly from (an area that has gone off, drawn a moment
-- longer); nil when it is in time.
local function flight_late(sp, o, targeted, hit)
  local lead = sp.cast + frame.wind
  if targeted and hit and hit < lead then
    return ("%s flies in %.2f s at the soonest"):format(sp.name, lead)
  end

  local due = targeted
  for _, zn in ipairs(frame.zones) do
    if inside(zn, o.x, o.y, o.z) then
      local t = time_left(zn, o)
      if t ~= false then
        due = true -- even a past-deadline lingering area leaves you needing to fly out
        if t and t >= 0 and t < lead then
          return ("%s flies in %.2f s at the soonest"):format(sp.name, lead)
        end
      end
    end
  end

  if not due then
    return sp.name .. ": nothing left to fly from"
  end

  return nil
end

-- The widest ring too big to walk out of (`big`) that (x, y) with feet at h is in, or nil: among
-- the areas to leave, or with Circles unguarded among the spells cast at you, which no spot is
-- otherwise checked against, or one you are outside of (`frame.aside`)
local function in_big(x, y, h)
  local widest
  for _, list in ipairs({ frame.zones, frame.targets, frame.aside }) do
    for _, zn in ipairs(list) do
      if zn.big and inside(zn, x, y, h) and (not widest or zn.r > widest.r) then
        widest = zn
      end
    end
  end

  return widest
end

-- Weighs the escape spell's spot at angle `a`, `dist` out, cut short at a wall, into `c`: the best
-- clear of hazards by spot_score (of equals, the one nearest `goal`), the one taken with every
-- weight at 0 (`plain`, Debug Mode), one ending in a hazard, and one ending in a big ring (`ring`).
local function weigh_blink(c, sp, o, goal, dist, a, t)
  local ux, uy = math.cos(a), math.sin(a)
  local from = Vector(o.x, o.y, o.z + KNEE)
  local f = fraction(from, Vector(o.x + ux * dist, o.y + uy * dist, o.z + KNEE))
  local len = f >= 1 and dist or math.max(0, f * dist - CELL / 2) -- stopped short of a wall
  local x, y = o.x + ux * len, o.y + uy * len
  local z = floor_at(x, y, o.z)
  if not z or danger(x, y, z, c.small) then
    return
  end

  -- In a big ring: a flight that has you untargetable, pressed so its blast lands in it (`timed`),
  -- if the blast comes before the flight ends. Warp Stone (`solid`) leaves you targetable
  local ring = in_big(x, y, z)
  if ring then
    local hit = t and time_left(ring, o)
    if sp.solid or not hit or hit > t + sp.dur - math.min(tuning.counter_lead, sp.dur / 2) then
      return
    end
  end

  local spot = {
    x = x, y = y, z = z,
    key = sp.key,
    name = sp.name,
    cast = sp.cast,
    dur = sp.dur,
    click = sp.click,
    solid = sp.solid, -- Warp Stone: you stay targetable (the simulator's `blocking` reads it)
  }
  local tie = 0.001 * (goal and sqrt((x - goal.x) ^ 2 + (y - goal.y) ^ 2) or -len)
  local h = hazard(x, y)
  if h > 0 and not ring then
    -- by a turret or enemy hero: only if no spot is clear of them
    if not c.risky_h or h < c.risky_h then
      c.risky, c.risky_h, spot.haz = spot, h, h
    end

    return
  end

  if not ring and (not c.plain_d or tie < c.plain_d) then
    c.plain, c.plain_d = spot, tie
  end

  local bound
  if ring then
    bound = c.ring_d and c.ring_d - tie or nil
  else
    bound = c.best_d and c.best_d - tie or nil
  end

  local d = spot_score(spot, bound) + tie
  if ring then
    -- only if no spot is clear of it
    if not c.ring_d or d < c.ring_d then
      spot.timed = true
      c.ring, c.ring_d = spot, d
    end

    return
  end

  if not c.best_d or d < c.best_d then
    c.best, c.best_d = spot, d
  end
end

-- the escape spell's spot: an aimed blink is sampled at several radii and tighter angles; one
-- that goes its whole range whatever is aimed at (`solid`, Warp Stone) is checked on the full ring
-- (5% short for an aimed blink, so the spot aimed at is in range).
local function blink_spot(sp, o, goal, t)
  local dist = sp.range * CFG.UNITS_PER_M * (sp.solid and 1 or 0.95)
  local c = { small = {} } -- the areas and those set aside but big rings, which weigh_blink checks itself
  for _, list in ipairs({ frame.zones, frame.aside }) do
    for _, zn in ipairs(list) do
      if not zn.big then
        c.small[#c.small + 1] = zn
      end
    end
  end

  local radii = sp.solid and { dist } or blink_radii(dist)
  for _, d in ipairs(radii) do
    local n = dirs_for(d)
    for k = 0, n - 1 do
      weigh_blink(c, sp, o, goal, d, k * 2 * pi / n, t)
    end
  end

  if c.best then
    c.best.over = c.plain ~= c.best and c.plain or nil
  end

  if c.best or c.risky or c.ring then
    return c.best or c.risky or c.ring
  end

  return nil, ("no %s spot within %.1f m is clear of it"):format(sp.name, dist / CFG.UNITS_PER_M)
end

-- Tag Along's spot (`ally`): of the friendly heroes and troopers in its range and in sight, outside
-- every area, the one the weights like best (of equals, the nearest `goal`); one by a turret or
-- enemy hero only if none is clear of them. `ent`: the unit, aimed at where it is at the press.
-- shortcut: the neutrals and bosses it also takes aren't looked for
local function ally_spot(sp, o, goal)
  local reach = sp.range * CFG.UNITS_PER_M * 0.95 -- 5% short, as a blink's
  local me, eye = U.handle(S.me), Vector(o.x, o.y, o.z + CFG.BODY_Z)
  local best, best_d, risky, risky_h
  for _, u in ipairs(U.units()) do
    local p = u.mine and u.h ~= me and (u.kind == "hero" or u.kind == "trooper") and U.try(u.e, "get_origin")
    if p and (p.x - o.x) ^ 2 + (p.y - o.y) ^ 2 + (p.z - o.z) ^ 2 <= reach * reach
      and not danger(p.x, p.y, p.z) and fraction(eye, Vector(p.x, p.y, p.z + CFG.BODY_Z), true) >= 1 then
      local spot = { x = p.x, y = p.y, z = p.z, ent = u.e, key = sp.key, name = sp.name, cast = sp.cast,
        dur = sp.dur, click = sp.click }
      local h = hazard(p.x, p.y)
      if h > 0 then
        if not risky_h or h < risky_h then
          spot.haz, risky, risky_h = h, spot, h
        end
      else
        local tie = 0.001 * (goal and sqrt((p.x - goal.x) ^ 2 + (p.y - goal.y) ^ 2) or 0)
        local d = spot_score(spot, best_d and best_d - tie or nil) + tie
        if not best_d or d < best_d then
          best, best_d = spot, d
        end
      end
    end
  end

  if best or risky then
    return best or risky
  end

  return nil, ("no ally within %.1f m is clear of it for %s"):format(reach / CFG.UNITS_PER_M, sp.name)
end

-- An ability dash's spot (`dash`), weighed as your dash's are: round you at tighter angles for its
-- whole range cut short at a wall (a dash runs its whole range), out of each area before it hits,
-- from its cast delay on
local function dash_spot(sp, o, goal)
  local dist = sp.range * CFG.UNITS_PER_M
  local c = {}
  local n = dirs_for(dist)
  for k = 0, n - 1 do
    weigh_dash(c, o, k * 2 * pi / n, goal, dist, sp.dur, dist / sp.dur, false, sp.cast)
  end

  local spot = c.best or c.risky
  if not spot then
    return nil, c.late and ("%s gets out in %.2f s at the soonest"):format(sp.name, c.late)
      or ("no %s spot within %.1f m is clear of it"):format(sp.name, sp.range)
  end

  spot.key, spot.name, spot.cast, spot.dash = sp.key, sp.name, sp.cast, true
  return spot
end

-- Meters clear over your head at `o`, up to ROOM_TRACE: the least of five traces, your middle and
-- HULL to each side, as one up the middle passes a door's lintel your shoulders hit. The world
-- alone: a hero or trooper above you is no ceiling
local function headroom(o)
  local head, up = o.z + CFG.HEAD, ROOM_TRACE * CFG.UNITS_PER_M
  local f = 1
  for _, d in ipairs({ { 0, 0 }, { HULL, 0 }, { -HULL, 0 }, { 0, HULL }, { 0, -HULL } }) do
    local x, y = o.x + d[1], o.y + d[2]
    f = math.min(f, fraction(Vector(x, y, head), Vector(x, y, head + up), true))
  end

  return f * ROOM_TRACE
end

-- whether a spell cast at you is one that follows you, not only a `big` ring sorted among them
local function follows_you()
  for _, zn in ipairs(frame.targets) do
    if not zn.big then
      return true
    end
  end

  return false
end

-- Your hero's escape spell `sp` (ability `ab`) cast at a spot clear of every area. Every area you
-- stand in has to hit after the flight starts: you are untargetable from then, and at the clear
-- spot after (or, in a big ring, its blast timed into the flight). Else nil and why not.
-- `targeted`: against a spell cast at you.
local function spell_out(sp, ab, o, t, goal, targeted)
  local why = spell_unready(sp, ab) or kept_for_worse(sp, o, targeted, t)
  if why then
    return nil, why
  end

  local need, room -- Flight: meters it has to climb, and clear overhead
  if sp.up then
    -- flying up loses no spell that follows you, and its key again ends it. A ring too big to walk
    -- out of (`big`, Concussive Combustion) is only among them with Circles unguarded: flown over
    if targeted and follows_you() then
      return nil, sp.name .. " loses no spell cast at you"
    end

    -- a big ring's blast is a dome as tall as the ring is wide, and its hero can walk under you:
    -- you have to be that high by the blast
    need = 0 -- meters over your feet the areas you stand in reach
    local ring = sp.peak and in_big(o.x, o.y, o.z)
    if ring then
      -- half your width over it, not the Safety Margin: at 3 m that would put 12 m over the peak
      need = (ring.r + HULL) / CFG.UNITS_PER_M
      if need > sp.peak then
        return nil, ("%s: tops out at %.1f m, this blast reaches %.1f"):format(sp.name, sp.peak, need)
      end
    end

    for _, zn in ipairs(frame.zones) do
      if inside(zn, o.x, o.y, o.z) then
        need = math.max(need, reach_over(zn, o) / CFG.UNITS_PER_M)
      end
    end

    -- climbed high enough by the soonest hit: `climb` m/s from `takeoff` after the press (and your
    -- wind-up let go), up to `peak`
    local up = t and sp.climb and math.min(sp.peak, sp.climb * math.max(0, t - frame.wind - sp.takeoff))
    if up and up < need then
      return nil, ("%s: %.1f m up by the hit, needs %.1f"):format(sp.name, up, need)
    end

    -- the ceiling has to be ROOM_SLACK higher than all of them: traced from your head, which is as
    -- far over your feet up there as down here
    room = need > 0 and headroom(o) or nil
    if room and room < need + ROOM_SLACK then
      return nil, ("%s: ceiling %.1f m over you, needs %.1f"):format(sp.name, room, need + ROOM_SLACK)
    end

    if U.has_modifier(S.me, sp.key) then
      return nil, sp.name .. " already up"
    end
  end

  -- a flight goes nowhere while you are held; one that blocks where you stand still goes when
  -- rooted
  local h = pinned()
  if h == "stunned" or h and not sp.block then
    return nil, ("%s: you are %s"):format(sp.name, h)
  end

  if sp.block then
    local spot
    spot, why = block_spot(sp, o, t)
    if spot and room then
      spot.room, spot.need = room, need + ROOM_SLACK -- for Debug Mode's press line
    end

    return spot, why
  end

  -- an ability dash outruns no spell cast at you, as your dash doesn't
  if sp.dash then
    if targeted then
      return nil, sp.name .. " loses no spell cast at you"
    end

    return dash_spot(sp, o, goal)
  end

  -- one that leaves you targetable (`solid`: Warp Stone) loses no spell that follows you; a `big`
  -- ring is warped out of
  if targeted and sp.solid and follows_you() then
    return nil, sp.name .. " loses no spell cast at you"
  end

  why = flight_late(sp, o, targeted, t)
  if why then
    return nil, why
  end

  if sp.ally then
    return ally_spot(sp, o, goal)
  end

  return blink_spot(sp, o, goal, t)
end

-- Each escape spell you own (U.EVADE_SPELLS, your hero's before an item), until one gets out.
-- Against an area they come in passes (`pass`), Counterspell after the first: the rest, then those
-- kept for last (`late` rows: Ethereal Shift, the longer cooldown) with "late", then the shields
-- (`shield`: the hit still lands) with "shield". Against a spell cast at you, all, in the table's
-- order, shields last.
local function blink_out(o, t, goal, targeted, pass)
  goal = around.toward or goal -- Aggressive Dodge: of equals, the spot nearest him
  local whys = {}
  for _, sp in ipairs(U.EVADE_SPELLS) do
    local its = sp.shield and "shield" or sp.late and "late" or nil
    local ab = (targeted or its == pass) and U.find_ability(S.me, sp.key)
    if ab then
      local spot, why = spell_out(sp, ab, o, t, goal, targeted)
      -- Warp Stone in a ring that follows its hero (`big`): pressed to be clear (`cast`) Hit Buffer
      -- before the blast, as warped out early he walks after you and has you again
      if spot and t and sp.solid and in_big(o.x, o.y, o.z) then
        spot.lead = tuning.counter_lead
      end

      if spot then
        return spot
      end

      whys[#whys + 1] = why
    end
  end

  if pass and #whys == 0 then
    return nil -- none in this pass: nothing to say
  end

  return nil, #whys > 0 and table.concat(whys, ", ") or "no evade spell"
end

-- An escape spell plan's press: aimed at its spot silently (the command looks there, your camera
-- doesn't) and pressed once, when the aim is on it; aimed on through the cast time.
local function cast(cmd, p)
  local sp = p.spell
  local ab = U.find_ability(S.me, sp.key)
  if not ab then
    return
  end

  -- an ability dash is aimed on through the dash too, in case it follows your aim
  if p.cast_at and abs(S.now - p.cast_at) > sp.cast + (sp.dash and sp.dur or 0) then
    return
  end

  -- Against a spell cast at you it waits for the hit: pressed so the hit lands Hit Buffer into the
  -- flight (no later than halfway through it). One that blocks waits so against an area too, and is
  -- pressed where you look. One that takes you up (Flight) is pressed at once: the higher by the
  -- hit. One given a `lead` (Warp Stone in a big ring) waits to be clear that long before it. One
  -- landing in a big ring (`timed`) waits as against a spell cast at you
  local left = p.t and p.t - (S.now - p.at)
  if (sp.lead or (p.targeted or sp.block or sp.timed) and not sp.up) and not p.cast_at
    and left > sp.cast + (sp.lead or math.min(tuning.counter_lead, sp.dur / 2)) then
    return
  end

  -- one that waited and can no longer be clear by the hit isn't pressed: it would be spent for
  -- nothing. The next plan finds it too late and tries the rest
  if sp.lead and not p.cast_at and left < sp.cast then
    if debugging() and not p.late_told then
      p.late_told = true
      U.log("dodge: %s not pressed, %s before the hit is under its %s", sp.name, secs(left),
        secs(sp.cast))
    end

    return
  end

  -- your own cast still holds it (a charge being let go, or its slash after): a press now is lost,
  -- so it waits and goes the command it comes free
  if not p.cast_at and busy(ab) then
    if debugging() and not p.busy_told then
      p.busy_told = true
      U.log("dodge: %s held back by your cast, %s before the hit: pressed once free", sp.name,
        secs(left or 0))
    end

    return
  end

  if sp.block then
    if p.cast_at then
      return
    end

    p.cast_at, S.evade_cmd = S.now, cmd
    HERO_LIB.cast_ability(cmd, S.me, ab, sp.self) -- `self`: the alternate cast, on yourself
    if debugging() then
      U.log("dodge: %s pressed, %s before the hit%s", sp.name, secs(p.t - (S.now - p.at)),
        sp.room and (" (%.1f m overhead, needs %.1f)"):format(sp.room, sp.need) or "")
    end

    return
  end

  -- one whose key only brings up its marker (`click`) is confirmed with a left click after its key,
  -- on every other command until `cast` is up, so that click comes before the game takes one
  if sp.click and p.cast_at then
    p.clicks = (p.clicks or 0) + 1
    if p.clicks % 2 == 1 then
      cmd:press(CLICK_KEY)
    elseif (math.tointeger(U.try(cmd, "get_orig_buttons_down_mask")) or 0) & CLICK_KEY ~= 0 then
      cmd:release(CLICK_KEY) -- held fire button: let go so the next odd command is a fresh click
    end
  end

  -- Debug Mode, once a plan: a press the aim has held up
  if debugging() and not p.cast_at and not p.slow and S.now - p.at > 0.05 then
    p.slow = true
    U.log("dodge: %s not pressed %.2f s after its plan: its aim isn't on the spot yet", sp.name,
      S.now - p.at)
  end

  -- Tag Along: at the unit's chest, where it is now
  local at = sp.ent and U.try(sp.ent, "get_origin")
  S.evade_cmd = cmd
  cmd:aim({ aim_pos = at and Vector(at.x, at.y, at.z + CFG.BODY_Z) or Vector(sp.x, sp.y, sp.z),
    target_ent = sp.ent, ability_ent = ab,
    aim_type = aim and aim.type.SILENT or 2,
    on_aimed_callback = function()
      if p.cast_at then
        return
      end

      p.cast_at = S.now -- before the press: one that fails isn't pressed again every command
      HERO_LIB.cast_ability(cmd, S.me, ab)
      if debugging() then
        U.log("dodge: %s pressed, aimed silently", sp.name)
      end
    end })
end

return {
  path_length = path_length,
  way_out = way_out,
  straight = straight,
  dash_out = dash_out,
  blink_out = blink_out,
  cast = cast,
}
