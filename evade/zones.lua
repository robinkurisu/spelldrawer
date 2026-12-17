-- Which danger areas the dodge counts: the areas drawn this frame (S.zones) sorted into those to
-- leave and the spells cast at you, less those you walked into yourself with Block Entering off;
-- each area's danger level, and when it hits you.

local U = require("utils.all")
local ui, debugging = require("menu.controls").ui, require("menu.controls").debugging

local CFG = U.CFG
local S = U.state
local abs = math.abs
local atan = math.atan
local sqrt = math.sqrt
local pi = math.pi

local tuning = require("evade.common").tuning
local frame = require("evade.common").frame
local ticked = require("evade.common").ticked

local HEIGHT = 150 -- an area further than this above or below your feet is on another floor
local DANGEROUS = 4 -- the danger level (spells.lua) from which a spell counts as dangerous
local DEADLY = 5 -- the top danger level: Use On's Extreme
local LOW_HEALTH = 0.5 -- at or under this share of your health, levels 3 and 4 count one higher
local SAME_SPOT = CFG.UNITS_PER_M -- an area's start within this of a cleared one's last frame is that one
local CLEARED_KEEP = 0.5 -- seconds a cleared spot outlives its area: a frame it isn't drawn
local GUARD_ITEM = { lane = "Lines", circle = "Circles", cone = "Cones" } -- Block Entering's item per shape

local cleared = {} -- { kind, x, y, r, seen, own }: areas of an unguarded shape you stood clear of
local was -- where you stood last frame
local free_logged_at = -math.huge -- when Debug Mode last logged an area you walked into

-- how far along lane `zn` (0 to 1) its centre line passes nearest (x, y)
local function along(zn, x, y)
  local ex, ey = zn.bx - zn.x, zn.by - zn.y
  return math.max(0, math.min(1, ((x - zn.x) * ex + (y - zn.y) * ey) / math.max(1, ex * ex + ey * ey)))
end

-- whether (x, y) with feet at h is inside area `zn`, widened by the Safety Margin
local function inside(zn, x, y, h)
  local margin = tuning.margin
  local r, zz = zn.r + margin, zn.z
  local dx, dy = x - zn.x, y - zn.y
  -- a lane: the distance to its centre line
  if zn.kind == "lane" then
    local t = along(zn, x, y)
    dx, dy, zz = dx - (zn.bx - zn.x) * t, dy - (zn.by - zn.y) * t, zz + (zn.bz - zz) * t
  end

  if abs(h - zz) > HEIGHT then
    return false
  end

  local d2 = dx * dx + dy * dy
  if d2 >= r * r then
    return false
  end

  -- a fan cut off short of its point (`near`: Sand Blast's, whose point lies behind its caster)
  if zn.near and d2 < math.max(0, zn.near - margin) ^ 2 then
    return false
  end

  if zn.kind ~= "cone" or d2 < margin * margin then
    return true
  end

  -- inside the fan's angle, widened so the margin holds at this distance too
  local off = abs((atan(dy, dx) - zn.yaw + pi) % (2 * pi) - pi)
  return off <= zn.half + margin / sqrt(d2)
end

-- How far over your feet at `o` area `zn` reaches, in units: a lane to its drawn box's top (`top`
-- over its path) where you stand; a ring or cone, drawn flat, HEIGHT over its floor, as `inside`
-- counts it
local function reach_over(zn, o)
  local zz = zn.z
  if zn.kind == "lane" then
    zz = zz + (zn.bz - zz) * along(zn, o.x, o.y)
  end

  return zz + (zn.top or HEIGHT) - o.z
end

-- whether (x, y) with feet at h is inside any of `list` (by default this frame's areas to leave and
-- those set aside, so no walk or dash ends in one). No table built per call: the search asks it per cell
local function danger(x, y, h, list)
  if list then
    for _, zn in ipairs(list) do
      if inside(zn, x, y, h) then
        return true
      end
    end

    return false
  end

  for _, zn in ipairs(frame.zones) do
    if inside(zn, x, y, h) then
      return true
    end
  end

  for _, zn in ipairs(frame.aside) do
    if inside(zn, x, y, h) then
      return true
    end
  end

  return false
end

-- whether Block Entering guards area `zn`'s shape (a wall, drawn as lanes, has its own item, Walls)
local function guard_on(zn)
  return ticked("sp_guard", zn.wall and "Walls" or GUARD_ITEM[zn.kind])
end

-- Whether `a` and `b` are one area, a frame apart: its shape, its size and where it starts. A
-- wall's pieces start 1 m apart and hold still, so half of that tells neighbours apart.
local function same_area(a, b)
  local d = b.wall and SAME_SPOT / 2 or SAME_SPOT
  return a.kind == b.kind and (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 < d * d
    and abs(a.r - b.r) < SAME_SPOT
end

-- the cleared area that `zn` is this frame, or nil
local function cleared_as(zn)
  for _, k in ipairs(cleared) do
    if same_area(k, zn) then
      return k
    end
  end

  return nil
end

-- Whether you walked into area `zn` yourself, at `o`. Areas of a shape Block Entering doesn't guard
-- that you stood clear of are remembered: walked into after that, the dodge leaves them be, but one
-- that came onto you (a lane its caster turned, a ball's ring rolling up) is still left.
local function walked_into(zn, o)
  local c = cleared_as(zn)
  local in_now = inside(zn, o.x, o.y, o.z)
  local prev = c and c.zn
  -- where you stood last frame against last frame's area, and your spot now against last frame's
  local was_in = prev and was and inside(prev, was.x, was.y, was.z)
  local was_here = prev and inside(prev, o.x, o.y, o.z)

  -- it follows one that moves (a cone's caster) or grows
  if c then
    c.seen, c.x, c.y, c.r, c.zn = S.now, zn.x, zn.y, zn.r, zn
  end

  if not in_now then
    if c then
      c.own = nil
    else
      table.insert(cleared, { kind = zn.kind, x = zn.x, y = zn.y, r = zn.r, seen = S.now, zn = zn })
    end

    return false
  end

  if not c then
    return false
  end

  -- one that came onto you is not walked into: only one already at your spot when you stepped in
  if not was_in then
    c.own = c.own or was_here
  end

  return c.own
end

-- a spell's danger level as it counts now. The Dangerous list (`marked`, draw/common) sets it first:
-- ticked, DANGEROUS at least; unticked, under it. Then the Extreme list (`deadly`): ticked, DEADLY;
-- unticked, under it. While your health is low, a level from just under DANGEROUS up counts one
-- higher: 3 as dangerous, 4 as deadly, so an unticked list still gives way to low health
local function level(zn)
  local d = zn.danger or 1
  if zn.marked == true then
    d = math.max(d, DANGEROUS)
  elseif zn.marked == false then
    d = math.min(d, DANGEROUS - 1)
  end

  if zn.deadly == true then
    d = DEADLY
  elseif zn.deadly == false then
    d = math.min(d, DEADLY - 1)
  end

  if frame.low_health and d >= DANGEROUS - 1 and d < DEADLY then
    return d + 1
  end

  return d
end

-- how an area stands against another when not both can be left: by its danger level, and of two at
-- one level the one that stuns, sleeps, roots, silences or disarms (`cc`) over one that only hurts
local function rank(zn)
  return 2 * level(zn) + (zn.cc and 1 or 0)
end

-- whether area `zn` is one of `gave`
local function given_up(zn, gave)
  for _, g in ipairs(gave) do
    if same_area(g, zn) then
      return true
    end
  end

  return false
end

-- `list` less the areas a plan gave up (`gave`, as drawn the frame it was made)
local function less(list, gave)
  local out = {}
  for _, zn in ipairs(list) do
    if not given_up(zn, gave) then
      table.insert(out, zn)
    end
  end

  return out
end

-- your health as a share, or nil when it doesn't read
-- shortcut: documented as a 0..1 share; a reading over 1 is taken as 0..100
local function health_share()
  local ok, hp = pcall(HERO_LIB.get_health_percent, S.me)
  hp = ok and tonumber(hp) or nil
  if hp and hp > 1 then
    hp = hp / 100
  end

  return hp
end

-- drops the cleared areas not seen for CLEARED_KEEP (abs, here and on the log timers: curtime
-- restarts on each map, and a time kept from the last one would hold until the new clock got past
-- it)
local function forget_cleared()
  for i = #cleared, 1, -1 do
    if abs(S.now - cleared[i].seen) > CLEARED_KEEP then
      table.remove(cleared, i)
    end
  end
end

-- this frame's drawn areas, less those under DANGEROUS while Dodge Only Dangerous's key is held
local function frame_areas()
  local ctl = ui.sp_danger_only
  if not ctl then
    return S.zones
  end

  local ok, only = pcall(ctl.IsDown, ctl)
  if not (ok and only == true) then
    return S.zones
  end

  local all = {}
  for _, zn in ipairs(S.zones) do
    if level(zn) >= DANGEROUS then
      table.insert(all, zn)
    end
  end

  return all
end

-- puts area `zn` among the areas to leave or the spells cast at you, or leaves it out
local function sort_zone(zn, o)
  local list = zn.kind == "target" and frame.targets or frame.zones
  -- a ring too big to walk out of (`big_area`) with its shape unguarded: never walked or dashed out
  -- of, only parried as a spell cast at you is, while you stand in it
  if zn.big and not guard_on(zn) then
    list = o and inside(zn, o.x, o.y, o.z) and frame.targets or frame.aside
  end

  local free = o and list == frame.zones and not guard_on(zn) and walked_into(zn, o)
  -- a ring shown well before it goes off (`prep`: Burrow's, 2 s) with its shape unguarded: your
  -- keys are yours until `prep` seconds before it, but no move ends in it. Guarded, it is walked
  -- out of as it appears
  local early = zn.prep and zn.at and zn.at - S.now > zn.prep and not guard_on(zn)
  if early then
    table.insert(frame.aside, zn)
  elseif not free then
    table.insert(list, zn)
  end

  if free and debugging() and abs(S.now - free_logged_at) > 1 then
    free_logged_at = S.now
    U.log("dodge: you walked into a %s yourself (Block Entering off for it): not dodged", zn.kind)
  end
end

-- whether a timed area is known harmless after its hit: a blast with `lingers == false` ends; one
-- that may linger (nil or true) stays a live, deadline-less danger while it is still drawn
local function expired(zn)
  return zn.at and zn.at < S.now and zn.lingers == false
end

-- Sorts this frame's drawn areas into frame.zones and frame.targets, once a frame.
local function pick_zones()
  frame.zones, frame.targets, frame.aside = {}, {}, {}
  local hp = health_share()
  frame.low_health = hp ~= nil and hp <= LOW_HEALTH
  forget_cleared()
  local o = S.me and U.try(S.me, "get_origin")
  for _, zn in ipairs(frame_areas()) do
    if not expired(zn) then
      sort_zone(zn, o)
    end
  end

  was = o
end

-- Seconds until area `zn` hits you at `o`: nil when it doesn't say (a danger for as long as it is
-- drawn), false when its shot has already gone past you, or (a growing wave) when it never reaches
-- you past its final radius.
local function time_left(zn, o)
  if zn.at then
    -- a wave rolling out (`grow`, units/s) passes where you stand before it is at its edge. Its
    -- margin is kept consistently with `inside`: the effective wave reaches `r + margin` at `at`
    local early = 0
    if zn.grow and zn.grow > 0 then
      local dist = sqrt((o.x - zn.x) ^ 2 + (o.y - zn.y) ^ 2)
      local reach = zn.r + tuning.margin
      if dist >= reach then
        return false
      end

      -- the wave starts at the centre `r / grow` before `at`, so never arrives before then
      early = math.max(0, math.min(zn.r, reach - dist) / zn.grow)
    end

    return zn.at - S.now - early
  end

  if not (zn.speed and zn.px) then
    return nil
  end

  local ex, ey = zn.bx - zn.x, zn.by - zn.y
  local d = ((o.x - zn.px) * ex + (o.y - zn.py) * ey) / math.max(1, sqrt(ex * ex + ey * ey)) -- shot to you
  if d < -(zn.r + tuning.margin) then
    return false
  end

  -- one that zaps all round it (`around`) and is on you now: its untimed ring is the danger, not a
  -- hit due now (timed at 0, Counterspell went each time it was up)
  if zn.around and d < zn.r then
    return false
  end

  -- its front reaches you `r` before its centre does, and `ahead` sooner when it strikes that far
  -- in front of its caster (Boot Kick); a wind-up's shot leaves after `delay`
  return (zn.delay or 0) + math.max(0, d - zn.r - (zn.ahead or 0)) / zn.speed
end

-- Whether an escape may answer the spells you face: an area you stand in (or, `targeted`, a spell
-- cast at you) not unticked in its list (`list`: "items" or "escape", from the Spells tab), of
-- danger `floor` or worse and, with `cc`, one that stuns, roots, silences or disarms. With no such
-- area to judge by, only an escape kept for nothing may go, as before the lists. With `t`, the hit
-- it is timed to, a spell that lands over `span` (how long it blocks) later is one it misses.
local function answers(o, targeted, list, floor, cc, t, span)
  local seen = false
  for _, zn in ipairs(targeted and frame.targets or frame.zones) do
    if targeted or o and inside(zn, o.x, o.y, o.z) then
      local left
      if t then
        if targeted then
          left = zn.at and zn.at - S.now
        else
          left = time_left(zn, o)
        end
      end

      -- a zone whose known hit has landed (or a shot gone past) doesn't justify an item; with a
      -- hit time, a spell blocking only after it also misses
      local skip = left == false or type(left) == "number" and left <= 0
        or left and left > t + (span or 0)
      if not skip then
        seen = true
        if zn[list] ~= false and level(zn) >= (floor or 1) and (not cc or zn.cc) then
          return true
        end
      end
    end
  end

  return not seen and not floor and not cc
end

-- Whether an area still threatens you at `o`; the seconds until the soonest one hits and that area
-- (nil: none says); and whether one is `urgent`. One that has gone off already (t < 0) is still
-- left, but is no hit to time a parry to.
local function threat(o)
  local hot, soonest, first, urgent = false, nil, nil, false
  for _, zn in ipairs(frame.zones) do
    local t = inside(zn, o.x, o.y, o.z) and time_left(zn, o)
    if t ~= false then
      hot, urgent = true, urgent or zn.urgent == true
      if t and t >= 0 and (not soonest or t < soonest) then
        soonest, first = t, zn
      end
    end
  end

  return hot, soonest, first, urgent
end

-- whether (x, y) is inside a guarded area that is still to hit someone there (a shot already past
-- it doesn't count)
local function threatened(x, y, h)
  for _, zn in ipairs(frame.zones) do
    if guard_on(zn) and inside(zn, x, y, h) and time_left(zn, { x = x, y = y }) ~= false then
      return true
    end
  end

  return false
end

-- whether a spell of DANGEROUS or over is cast at you or has you in its area now. A plan keeps it
-- once true (spellkeys), as you walk out of the area. A heavy melee isn't a spell: never dangerous
local function dire_now()
  for _, zn in ipairs(frame.targets) do
    if level(zn) >= DANGEROUS then
      return true
    end
  end

  local o = S.me and U.try(S.me, "get_origin")
  for _, zn in ipairs(o and frame.zones or {}) do
    if level(zn) >= DANGEROUS and inside(zn, o.x, o.y, o.z) then
      return true
    end
  end

  return false
end

return {
  inside = inside,
  reach_over = reach_over,
  danger = danger,
  level = level,
  answers = answers,
  rank = rank,
  less = less,
  pick_zones = pick_zones,
  time_left = time_left,
  threat = threat,
  threatened = threatened,
  dire_now = dire_now,
}
