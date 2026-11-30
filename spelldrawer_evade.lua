-- Spell Drawer | dodge: while you stand in a drawn danger area (S.zones, which draw.lua fills each
-- frame), searches a grid around you for the nearest spot outside every area that you can walk to.
-- If walking there leaves each area before it hits, it walks you; if only a dash gets you clear in
-- time, it dashes; failing that, your hero's own evade spell (U.EVADE_SPELLS) is cast at a clear spot
-- without turning your camera; failing that, with Counterspell, it parries the hit; if nothing
-- works, it sends nothing. This file plans (E.update, into S.dodge); spelldrawer_steer.lua, loaded
-- at its end, sends the plan's inputs (E.steer)

local U = require("spelldrawer_util")
local ui = require("spelldrawer_menu").ui

local CFG, S = U.CFG, U.state
local abs, atan, sqrt, pi = math.abs, math.atan, math.sqrt, math.pi

local E = {}

local CELL = 40        -- grid step, units (about a metre)
local REACH = 14       -- cells searched each way, so a safe spot at most ~14 m off
-- MARGIN, REACT and COUNTER_LEAD are the Tuning card's (Evade tab), read once a frame by E.update
local MARGIN = CFG.DEFAULTS.sp_margin * CFG.UNITS_PER_M -- units kept from an area's edge: your half-width and some slack
local HEIGHT = 150     -- an area further than this above or below your feet is on another floor
local DANGER_COST = 5  -- a step into an area costs this many safe steps: the path leaves danger the quickest way
local STEP_UP = 30     -- tallest step walked up; taller is a wall
local DROP = 120       -- deepest step walked down; deeper is a ledge the search won't take
local KNEE = 40        -- wall traces run this far above the floor, over steps and curbs
local REPLAN = CFG.DEFAULTS.sp_replan -- seconds between searches while dodging, as the areas move (Path Refresh)
local REACT = CFG.DEFAULTS.sp_react -- seconds from deciding to the move taking hold: a tick or two of input
local MIN_REACT = 0.1 -- Reaction Time's floor (its slider's minimum)
-- Seconds a wind-up of yours still takes to let go (Release Spells), 0 with none: counted into REACT
-- and an escape spell's cast time (E.update), so a walk, dash or escape spell that would be hit after
-- letting go isn't planned and the charge is kept. A parry isn't held to it: its tap ends a cast
local wind = 0 -- E.wind_up's answer; the input side defines it (spelldrawer_steer.lua)
local DODGE_GAP = CFG.DEFAULTS.sp_dodge_gap -- seconds after a dodge ends before another starts (Dodge Interval)
local dodge_ended = -math.huge -- S.now the last dodge ended
local WALK_SLACK = 0.12 -- seconds a walk must beat the hit by to be taken before a dash
local GIVE_TRIES = 6   -- searches at most, a plan, for a way out of some areas when none gets out of all
local WALK_SPEED = 7   -- m/s, when your hero's EMaxMoveSpeed doesn't read
local DASH_DIST, DASH_TIME = 5, 0.25 -- meters and seconds of a ground dash, when its stats don't read
local DASH_MIN = 0.5 -- share of a dash's length a wall may leave of it; cut shorter, it isn't taken
local AIR_DASH_DIST, AIR_DASH_TIME = 8, 0.47 -- an air dash's, hero_base EAirDashDistanceInMeters / EAirDashDuration

-- On E, here and below: what the input side (spelldrawer_steer.lua) reads or sets too
E.COUNTER_LEAD = CFG.DEFAULTS.sp_parry_lead -- seconds before the hit the parry is tapped: inside its window
-- seconds from the parry tap to its modifier on you. It is your ping's, so each parry that comes up on
-- its first tap measures it (parry, parry_melee): 0.03-0.05 s in one match, 0.20-0.31 s in another
-- (9 of 9, 2026-11-28). Never under the 0.05 it was fixed at, nor over 0.35
E.PARRY_LAG = 0.05
local COUNTER_WINDOW = 0.8 -- seconds a Counterspell parry blocks (vdata SpellParryDuration), if the item doesn't say
local COUNTER_COOLDOWN = 23 -- seconds Counterspell is down after a block (vdata AbilityCooldown), if the item doesn't say

-- S.zones split once a frame by E.update: the drawn areas, and apart from them the spells cast at
-- you ("target"). No spot is out of those, so the search, the dash and the guard leave them be
local zones, targets = {}, {}

-- whether (x, y) with feet at h is inside an area, widened by MARGIN
local function inside(zn, x, y, h)
  local r, zz = zn.r + MARGIN, zn.z
  local dx, dy = x - zn.x, y - zn.y
  if zn.kind == "lane" then -- distance to the lane's centre line
    local ex, ey = zn.bx - zn.x, zn.by - zn.y
    local t = math.max(0, math.min(1, (dx * ex + dy * ey) / math.max(1, ex * ex + ey * ey)))
    dx, dy, zz = dx - ex * t, dy - ey * t, zz + (zn.bz - zz) * t
  end
  if abs(h - zz) > HEIGHT then return false end
  local d2 = dx * dx + dy * dy
  if d2 >= r * r then return false end
  -- a fan cut off short of its point (`near`: Sand Blast's, whose point lies behind its caster)
  if zn.near and d2 < math.max(0, zn.near - MARGIN) ^ 2 then return false end
  if zn.kind ~= "cone" or d2 < MARGIN * MARGIN then return true end
  -- inside the fan's angle, widened so the margin holds at this distance too
  local off = abs((atan(dy, dx) - zn.yaw + pi) % (2 * pi) - pi)
  return off <= zn.half + MARGIN / sqrt(d2)
end

local function danger(x, y, h, list)
  for _, zn in ipairs(list or zones) do
    if inside(zn, x, y, h) then return true end
  end
  return false
end

-- Block Entering's menu item for each area shape; an unticked shape is never guarded. A wall
-- (Grasping Hands) is drawn as lanes but has its own item, Walls
local GUARD_ITEM = { lane = "Lines", circle = "Circles", cone = "Cones" }
-- whether `item` is ticked in the multi-select `menu` (its ui key); an unreadable setting counts as on
local function ticked(menu, item)
  local ok, on = pcall(function() return ui[menu]:Get(item) end)
  return not ok or on ~= false
end
local function guard_on(zn) return ticked("sp_guard", zn.wall and "Walls" or GUARD_ITEM[zn.kind]) end

-- Areas of a shape unticked in Block Entering that you stood clear of: walked into after that, the
-- dodge leaves them be, but one that lands on you is still left. Held to lingering areas (no hit
-- time), a lane you were dodged out of and walked back into was dodged again, Lines ticked or not
-- (2026-11-12). Areas are drawn anew each frame, so each is known by its shape, its size and where it
-- starts: by shape and start alone, a small ring inside a big one shared its memory, and standing
-- clear of the small one took the big one's "walked into" away a frame on
local cleared = {}                 -- { kind, x, y, r, seen, own }: such areas you stood clear of
local SAME_SPOT = CFG.UNITS_PER_M  -- an area's start within this of a cleared one's last frame is that one
local CLEARED_KEEP = 0.5           -- seconds a cleared spot outlives its area: a frame it isn't drawn
local free_logged_at = -math.huge
local was                          -- where you stood last frame

-- whether `a` and `b` are one area, a frame apart: its shape, its size and where it starts
local function same_area(a, b)
  -- a wall's pieces start 1 m apart and hold still: half of that tells neighbours apart. At the
  -- whole of it they shared one memory, and a wall you walked into yourself was dodged
  local d = b.wall and SAME_SPOT / 2 or SAME_SPOT
  return a.kind == b.kind and (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 < d * d and abs(a.r - b.r) < SAME_SPOT
end

-- whether you walked into area `zn` yourself, at `o`
local function walked_into(zn, o)
  local c
  for _, k in ipairs(cleared) do
    if same_area(k, zn) then c = k break end
  end
  if c then c.seen, c.x, c.y, c.r = S.now, zn.x, zn.y, zn.r end -- it follows one that moves (a cone's caster) or grows
  if not inside(zn, o.x, o.y, o.z) then
    if c then c.own = nil else cleared[#cleared + 1] = { kind = zn.kind, x = zn.x, y = zn.y, r = zn.r, seen = S.now } end
    return false
  end
  if not c then return false end
  -- one that came onto you (a lane its caster turned, a ball's ring rolling up) takes in where you
  -- stood last frame too: not walked into, and dodged
  c.own = c.own or not (was and inside(zn, was.x, was.y, was.z))
  return c.own
end

local DANGEROUS = 4 -- the danger level (spells.lua) from which a spell counts as dangerous
local LOW_HEALTH = 0.35 -- at or under this share of your health, the level below counts as dangerous too
local low_health = false -- whether you are that low, as of this frame's pick_zones

-- a spell's danger level as it counts now: one a level under DANGEROUS is dangerous while your health is low
local function level(zn)
  local d = zn.danger or 1
  if low_health and zn.low_danger then return zn.low_danger end -- a spell's own level for low health
  return d == DANGEROUS - 1 and low_health and DANGEROUS or d
end

-- How an area stands against another when not both can be left: by its danger level, and of two at
-- one level the one that stuns, sleeps, roots, silences or disarms (`cc`) over one that only hurts
local function rank(zn) return 2 * level(zn) + (zn.cc and 1 or 0) end

-- `list` less the areas a plan gave up (`gave`, as drawn the frame it was made)
local function less(list, gave)
  local out = {}
  for _, zn in ipairs(list) do
    local gone = false
    for _, g in ipairs(gave) do
      if same_area(g, zn) then gone = true break end
    end
    if not gone then out[#out + 1] = zn end
  end
  return out
end

local function pick_zones()
  zones, targets = {}, {}
  local okh, hp = pcall(HERO_LIB.get_health_percent, S.me)
  hp = okh and tonumber(hp) or nil
  -- shortcut: documented as a 0..1 share; a reading over 1 is taken as 0..100
  if hp and hp > 1 then hp = hp / 100 end
  low_health = hp ~= nil and hp <= LOW_HEALTH
  for i = #cleared, 1, -1 do
    -- abs, here and on the log timers below: curtime restarts on each map, and a time kept from the
    -- last one would hold until the new clock got past it
    if abs(S.now - cleared[i].seen) > CLEARED_KEEP then table.remove(cleared, i) end
  end
  local o = S.me and U.try(S.me, "get_origin")
  -- Dodge Only Dangerous, while its key is held: spells under DANGEROUS aren't there for the dodge
  local all = S.zones
  local okd, only = pcall(function() return ui.sp_danger_only:IsDown() end)
  if okd and only == true then
    all = {}
    for _, zn in ipairs(S.zones) do
      if level(zn) >= DANGEROUS then all[#all + 1] = zn end
    end
  end
  for _, zn in ipairs(all) do
    local list = zn.kind == "target" and targets or zones
    -- a ring too big to walk out of (`big_area`) with its shape unticked: never walked or dashed
    -- out of, only parried, as a spell cast at you is, while you stand in it
    if zn.big and not guard_on(zn) then list = o and inside(zn, o.x, o.y, o.z) and targets or {} end
    local free = o and list == zones and not guard_on(zn) and walked_into(zn, o)
    -- a ring shown well before it goes off (`prep`: Burrow's, 2 s) with its shape unticked: your
    -- keys are yours until `prep` seconds before it. Ticked, it is walked out of as it appears
    local early = zn.prep and zn.at and zn.at - S.now > zn.prep and not guard_on(zn)
    if not free and not early then list[#list + 1] = zn end
    if free and ui.sp_debug:Get() and abs(S.now - free_logged_at) > 1 then
      free_logged_at = S.now
      U.log("dodge: you walked into a %s yourself (Block Entering off for it): not dodged", zn.kind)
    end
  end
  was = o
end

-- Hazards: places a dodge keeps out of besides spells, as circles on the flat: enemy turrets
-- ticked in Avoid Turrets (TURRET_KEEP of their range round them) and enemy heroes (CFG.HERO_KEEP). They only
-- choose between ways out of a spell: one still ends in them when no other way gets out, as a
-- spell's hit is sure and a turret's isn't
local hazards = {}
local HAZARD_COST = 3 -- a step at a hazard's middle costs this many more safe steps, less nearer its edge
local DETOUR = 16     -- cost (about cells) past the nearest way out the search goes on for one clear of hazards
-- Aggressive Dodge, while its key is held: no hazards, and of the ways out up to AGGRO_DETOUR further
-- than the nearest, the one ending nearest `toward`, the nearest enemy hero: a dodge angled at him
local toward
local AGGRO_DETOUR = 4
-- `lean`, the way you are going (your run, else the last plan's spot), costs a step a share more the
-- further it turns from it, TURN at a turn back: too little to lengthen a way out, it only breaks a
-- tie, so two equal ways out (the middle of a lane) don't flip from one search to the next. A Smooth
-- mode that turned 1.5 made no difference you could see against hooks, and was taken out (2026-11-10)
local lean
local TURN = 0.02
local MOVING = CFG.UNITS_PER_M -- u/s: slower than this you aren't going anywhere
local track, motion -- where you were ~0.1 s ago, and your speed from it (get_velocity reads in local space)
local AGGRO_KEEP = 3 * CFG.UNITS_PER_M -- no nearer him than this: a first try walked onto him
-- Of the ways out clear of hazards up to CHOICE further than the nearest such, the one that scores
-- best (spot_score: units, lower the better) on four things weighed against each other, each by
-- its Evade Weights slider (`weight`). Only a tie-breaker: it never lengthens the way through a
-- spell by a whole step, and none of it counts while Aggressive Dodge is held. Until 2026-11-17 a
-- spot out of sight came before all else, then your walker: cover on the enemy's side won over
-- open ground by your team
-- Retreat: units gained along `home`, the way back: toward your nearest guardian or walker behind
--   you, else your Patron (with none to read, away from the enemy heroes in `eyes`). Counts double at low health, and half as much again for each enemy hero
--   within FIGHT you are outnumbered by, up to three times
-- Team: units nearer a friend in `friends`, from `far` off it down to `keep`: an ally hero (no
--   nearer than TEAM_KEEP, so one blast doesn't take you both) or your walker, from its attack range
-- Cover: COVER for each enemy hero who sees the spot: `eyes`, the heads of those within SIGHT of you
-- Momentum: units gained along `lean`, the way you were going: a dodge that turns you back less
-- Two more (Clearance from other spells, Room from walls) were built and taken out the same day
-- (2026-11-17), as Momentum was, put back the day after: in 62 logged dodges none decided one
local CHOICE = 4
local home, friends, eyes = nil, {}, {}
local weight = { retreat = 1, team = 1, cover = 1, momentum = 1 }
local home_scale = 1 -- what Retreat counts times, as of the last search: for Debug Mode
local TEAM_KEEP, TEAM_FAR = 5 * CFG.UNITS_PER_M, 20 * CFG.UNITS_PER_M
local FIGHT = 25 * CFG.UNITS_PER_M
local COVER = 6 * CFG.UNITS_PER_M
local SIGHT = 50 * CFG.UNITS_PER_M
local CUT = 1e9 -- added to the score of a dash a wall cuts short: past any score, so a whole one comes first
local DASH_SLACK = 0.05 -- seconds a dash must beat the hit by for the weights to pick it
local TIGHT = 1e6 -- added to one that doesn't: past any score and under CUT

-- how deep (x, y) is in the hazards: 0 out of them all, up to 1 at one's middle
local function hazard(x, y)
  local depth = 0
  for _, hz in ipairs(hazards) do
    local d2 = (x - hz.x) ^ 2 + (y - hz.y) ^ 2
    if d2 < hz.r * hz.r then depth = math.max(depth, 1 - sqrt(d2) / hz.r) end
  end
  return depth
end

local function fraction(a, b, world)
  local tr = U.trace_line(a, b, nil, world)
  local f = tr and U.field(tr, "fraction")
  return type(f) == "number" and f or 0 -- a failed trace counts as blocked
end

-- how many enemy heroes see a hero standing on cell `c`: walls only, a failed trace counts as hidden
local function seen(c)
  local chest, n = Vector(c.x, c.y, c.z + CFG.BODY_Z), 0
  for _, eye in ipairs(eyes) do
    if fraction(eye, chest, true) >= 1 then n = n + 1 end
  end
  return n
end

-- how good `c` is to end a dodge on: the four weights (above) in units, lower the better.
-- Sight is traced only for a spot that would beat `best` with no enemy seeing it. With `parts`
-- (Debug Mode), what each weight put in is left in it by name
local function spot_score(c, best, parts)
  local p, pull = parts or {}, 0
  p.retreat = home and -weight.retreat * (c.x * home.x + c.y * home.y) or 0
  for _, f in ipairs(friends) do
    pull = math.max(pull, f.far - math.max(f.keep, sqrt((c.x - f.x) ^ 2 + (c.y - f.y) ^ 2)))
  end
  p.team = -weight.team * pull
  p.momentum = lean and -weight.momentum * (c.x * lean.x + c.y * lean.y) or 0
  local s = p.retreat + p.team + p.momentum
  if weight.cover == 0 or not parts and best and s >= best then
    p.cover = 0
    return s
  end
  p.cover = weight.cover * COVER * seen(c)
  return s + p.cover
end

-- Debug Mode: the weights at work, written only when they took a dodge somewhere other than
-- `other` (a walk's nearest way out, the dash out soonest, an escape spell's spot with every weight
-- at 0). What each weight put in for the spot taken over that one, and the sliders as set
local function log_weights(took, other, what)
  local a, b, m, says, sliders = {}, {}, CFG.UNITS_PER_M, {}, {}
  local sum = spot_score(other, nil, b) - spot_score(took, nil, a)
  for _, k in ipairs({ "retreat", "team", "cover", "momentum" }) do
    says[#says + 1] = ("%s %+.1f"):format(k, (b[k] - a[k]) / m)
    sliders[#sliders + 1] = ("%s %.2f"):format(k, weight[k] / 2 / (k == "retreat" and home_scale or 1))
  end
  -- a dash the weights score even with the soonest is the one ending nearest the walk's way out
  U.log("dodge weights: took %s, the two %.1f m apart. In its favour, m: %s%s. Sliders: %s; retreat counted x%.1f",
    what, sqrt((took.x - other.x) ^ 2 + (took.y - other.y) ^ 2) / m, table.concat(says, ", "),
    abs(sum) < 0.05 * m and " (even: taken as the one nearest the walk's way out)" or "",
    table.concat(sliders, ", "), home_scale)
end

-- the floor under (x, y) within a step up or a drop down from height z; nil for a wall (the trace
-- starts in it or lands on top of it) or a ledge (nothing below)
local function floor_at(x, y, z)
  local f = fraction(Vector(x, y, z + KNEE), Vector(x, y, z - DROP))
  if f >= 1 then return nil end
  local fz = z + KNEE - (KNEE + DROP) * f
  if fz > z + STEP_UP then return nil end
  return fz
end

-- nothing in the way between two cells, at knee height so steps aren't walls. The trace runs HULL
-- past `b`: a cell with a wall that near ahead is one you'd be walked into, your body being wider
-- than the line
local HULL = 20 -- units: about half a hero's width
local function clear(a, b)
  local dx, dy = b.x - a.x, b.y - a.y
  local k = HULL / math.max(1, sqrt(dx * dx + dy * dy))
  return fraction(Vector(a.x, a.y, a.z + KNEE), Vector(b.x + dx * k, b.y + dy * k, b.z + KNEE)) >= 1
end

-- binary heap of cells by path cost, cheapest on top; a cell is pushed again when its cost drops,
-- and its stale copies are skipped when popped
local function push(h, c)
  local i = #h + 1
  h[i] = c
  while i > 1 do
    local p = math.floor(i / 2)
    if h[p].g <= c.g then break end
    h[i], h[p], i = h[p], c, p
  end
end

local function pop(h)
  local top, last, n = h[1], h[#h], #h - 1
  h[#h] = nil
  if n == 0 then return top end
  local i = 1
  while true do
    local l = 2 * i
    if l > n then break end
    if l < n and h[l + 1].g < h[l].g then l = l + 1 end
    if h[l].g >= last.g then break end
    h[i], i = h[l], l
  end
  h[i] = last
  return top
end

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

local function path_to(c)
  local path = {}
  while c do table.insert(path, 1, c) c = c.from end
  return path
end

-- uniform-cost search out from `o`: the first cell outside every area to come off the heap is the
-- cheapest to reach, so it is both the safe spot and the end of the path there. Each cell's floor
-- is traced once, when first reached; a wall between two cells only when that step would be taken.
-- With hazards it goes on, DETOUR further, for the first one out of them too; failing that, the
-- one least deep in them. Of the ways out clear of hazards up to CHOICE further than the nearest,
-- the one spot_score likes best. Aggressive, AGGRO_DETOUR further for the one nearest `toward`.
-- `near` is the nearest way out, hazards or not
local function search(o)
  local W = 2 * REACH + 1
  local start = { i = 0, j = 0, x = o.x, y = o.y, z = o.z, g = 0, hot = true, haz = hazard(o.x, o.y) }
  local cells, heap, goal = { [REACH * W + REACH] = start }, { start }, nil
  local near, least, first
  -- inside a turret whose range takes in all the search reaches there is no cell out of it to look
  -- for: only a short way on, for the least deep. Hunting for one traced 1194 times, 248 without
  local detour, corner = DETOUR, REACH * CELL * 1.415
  for _, hz in ipairs(hazards) do
    if hz.r > corner and (o.x - hz.x) ^ 2 + (o.y - hz.y) ^ 2 < (hz.r - corner) ^ 2 then detour = DETOUR / 4 end
  end
  if toward then detour = AGGRO_DETOUR end
  while #heap > 0 do
    local c = pop(heap)
    if near and c.g > near.g + detour or first and c.g > first.g + CHOICE then break end
    if not c.done then
      c.done = true
      if not c.hot then
        near = near or c
        if c.haz == 0 and not toward then
          first = first or c
          -- Only where a walk ends: the first cell out of the areas on its way, as a dodge is
          -- over once you are out. One further on made the walk read longer than it is, and
          -- a walk that reads close to the hit is dashed. A longer way has to be worth its length
          if c == first or c.from.hot then
            local extra = (c.g - first.g) * CELL
            c.score = extra + spot_score(c, goal and goal.score - extra)
            if not goal or c.score < goal.score then goal = c end
          end
        else
          c.score = toward and math.max(AGGRO_KEEP ^ 2, (c.x - toward.x) ^ 2 + (c.y - toward.y) ^ 2) or c.haz
          if not least or c.score < least.score then least = c end
        end
      end
      for _, d in ipairs(DIRS) do
        local i, j = c.i + d[1], c.j + d[2]
        if abs(i) <= REACH and abs(j) <= REACH then
          local key = (i + REACH) * W + j + REACH
          local n = cells[key]
          if not n then
            local x, y = o.x + i * CELL, o.y + j * CELL
            local z = floor_at(x, y, c.z)
            n = { i = i, j = j, x = x, y = y, z = z or c.z, g = math.huge, blocked = not z }
            n.hot = z ~= nil and danger(x, y, z)
            n.haz = hazard(x, y)
            cells[key] = n
          end
          local diag = d[1] ~= 0 and d[2] ~= 0
          local turn = lean and 1 + TURN * (1 - (d[1] * lean.x + d[2] * lean.y) / (diag and 1.414 or 1)) / 2 or 1
          local g = c.g + (diag and 1.414 or 1) * turn
            * ((n.hot and DANGER_COST or 1) + HAZARD_COST * n.haz)
          if not n.blocked and not n.done and g < n.g and n.z - c.z <= STEP_UP and clear(c, n) then
            n.g, n.from = g, c
            push(heap, n)
          end
        end
      end
    end
  end
  goal = goal or least
  local plan = { cells = {}, goal = goal, k = 2, at = S.now, from = start, near = near, first = first }
  for _, c in pairs(cells) do plan.cells[#plan.cells + 1] = c end
  if goal then plan.path = path_to(goal) end
  return plan
end

local logged_at, logged_mode, stats_logged = -math.huge, nil, false
local DASH_CHECK = 0.15 -- seconds after a dash tap that Debug Mode checks it went
-- the same check sooner while a parry roots you, to tap again close to when it lets go: a tap
-- 0.27-0.29 s into a parry never went, one 0.43-0.45 s in always did (8 Singularity casts, 2026-11-10)
local DASH_RETRY = 0.04
-- the parry against an area that outlasts it (`lingers`) goes this long before the hit, not Parry
-- Lead: the time before it is walked away from the caster, as the parry roots you, and a dash out
-- has ~0.4 s of the parry left whenever it is tapped. 7 m of Singularity took 0.46-0.54 s to dash
-- out of; those were caught, and those under 0.44 s got out
local LINGER_LEAD = 0.1
local shielded          -- while a parry holds: when it lets an area with no hit time of its own take you
-- E.last_dash: where the last dash was tapped from and to (E.steer sets it), until it is checked
local last_hp           -- your health last frame, for Debug Mode's "you lost" line
local BIG_HIT = 30      -- health: a hit this big lists what enemies did before it (a burn ticks 10)
local last_area         -- Debug Mode: the last cone or lane seen and where it first pointed, for a hit in it

local function camera_yaw(cmd)
  local ok, cam = pcall(function() return utils.get_camera_angles() end)
  local a = ok and cam or (cmd and U.field(cmd, "viewangles"))
  local yaw = a and tonumber(U.field(a, "yaw"))
  return yaw, ok and cam and "camera" or "viewangles"
end

-- one of your hero's stats (an EStatsType name), or `default` when it doesn't read
local function stat(name, default)
  local id = EStatsType and EStatsType[name]
  local v = id and tonumber(U.try(S.me, "get_scaling_stat", id))
  if not v or v <= 0 then v = id and tonumber(U.try(S.me, "get_starting_stat", id)) end
  return v and v > 0 and v or default
end

-- a speed stat in units/s, or `default_mps` m/s when it doesn't read. Hero speeds read in units/s
-- (EMaxMoveSpeed ~275 in game, taken as m/s it made walking look 39x too fast); one under 50 is m/s
local function speed_stat(name, default_mps)
  local v = stat(name, nil)
  if not v then return default_mps * CFG.UNITS_PER_M end
  return v < 50 and v * CFG.UNITS_PER_M or v
end

-- What holds you where you stand: "stunned" (stunned, asleep, knocked down or dragged: nothing you
-- press goes out), "rooted" (no walk, dash or flight, but a parry or a spell that blocks still goes),
-- or nil. In a Yamato match (2026-11-18) parry was tapped 4 times 0.34 s into a Shoulder Charge stun
-- and the 384 hit landed; a dash tapped in Captivating Read's root moved you 0.2 m and its 236 landed.
-- The names: knockdown and the charge drags were logged as modifiers on you, their states unread
local HOLD_NAMES = { "modifier_citadel_knockdown", "modifier_charge_drag_enemy" }
-- `mods`: your modifiers, when the caller has just read them (E.steer, once a command)
local function pinned(mods)
  local st = EModifierState
  if st and U.try(S.me, "has_any_modifier_state", st.MODIFIER_STATE_STUNNED, st.MODIFIER_STATE_IS_ASLEEP) == true then
    return "stunned"
  end
  local rooted = st and U.try(S.me, "has_modifier_state", st.MODIFIER_STATE_IMMOBILIZED) == true
  mods = mods or S.me and U.try(S.me, "get_modifiers")
  for _, m in ipairs(type(mods) == "table" and mods or {}) do
    local n = U.try(m, "get_name") or ""
    for _, h in ipairs(HOLD_NAMES) do
      if n:find(h, 1, true) then return "stunned" end
    end
    -- Captivating Read's root (ability_bookworm_aoemagic/areamodifier/root), its state unread
    rooted = rooted or n:sub(-5) == "/root"
  end
  return rooted and "rooted" or nil
end

-- Your walking speed in units/s with the slows on you now. Captivating Read slows you in its circle:
-- walks planned at full speed ("walking takes 0.74 s, hits in 1.23 s") were caught 3 of 4 times as
-- you crawled at 57-95 u/s (2026-11-18). Also the slow taken off, 0 to 0.9, for Debug Mode
-- shortcut: whether the sum reads as a percent (30) or a share (0.3) is unmeasured; over 1 is taken
-- as a percent. Debug Mode's walk line shows it: "slowed, amount unread" means it read 0 while slowed
local function walk_speed()
  local mv = EModifierValue
  local slow = mv and tonumber(U.try(S.me, "get_sum_modifier_value", mv.MODIFIER_VALUE_MOVEMENT_SPEED_SLOW_PERCENT, 0)) or 0
  if slow > 1 then slow = slow / 100 end
  slow = math.min(math.max(slow, 0), 0.9)
  local v = speed_stat("EMaxMoveSpeed", WALK_SPEED) * (1 - slow)
  -- Your own cast or channel holds you to a crawl no slow reads: 36 of 122 looks at a dodge under way
  -- had you under 2 m/s in one (Power Slash's wind-up 1.3-1.6 m/s, Shadow Transformation 0), each
  -- planned at 8.2 m/s: "walking takes 0.97 s" at 1.3 m/s (2026-11-28). So in one it is the speed
  -- E.steer measured (S.crawl), and `true` for Debug Mode's walk line
  -- shortcut: known only once you have moved 0.25 s in that cast, so a plan made sooner is at full speed
  local c = S.crawl
  if c and c.v and abs(S.now - c.at) < 0.1 and c.v < v then return c.v, slow, true end
  return v, slow
end

-- seconds until area `zn` hits you at `o`: nil when it doesn't say (a danger for as long as it is
-- drawn), false when its shot has already gone past you
local function time_left(zn, o)
  if zn.at then
    -- a wave rolling out (`grow`, units/s) passes where you stand before it is at its edge
    local early = zn.grow and (zn.r - sqrt((o.x - zn.x) ^ 2 + (o.y - zn.y) ^ 2)) / zn.grow or 0
    return zn.at - S.now - math.max(0, early)
  end
  if not (zn.speed and zn.px) then return nil end
  local ex, ey = zn.bx - zn.x, zn.by - zn.y
  local d = ((o.x - zn.px) * ex + (o.y - zn.py) * ey) / math.max(1, sqrt(ex * ex + ey * ey)) -- shot to you
  if d < -(zn.r + MARGIN) then return false end
  -- one that zaps all around it (`around`) and is on you now: its untimed ring is the danger, not a hit
  -- due now. Timed at 0, Counterspell went on Lightning Ball each time it was up, 1.3 s apart, while
  -- the ball sat on you (2026-11-11)
  if zn.around and d < zn.r then return false end
  -- its front reaches you `r` before its centre does, and `ahead` sooner when it strikes that far in
  -- front of its caster (Boot Kick); a wind-up's shot leaves after `delay`
  return (zn.delay or 0) + math.max(0, d - zn.r - (zn.ahead or 0)) / zn.speed
end

-- whether an area still threatens you at `o`, and the seconds until the soonest one hits (nil: none says)
local function threat(o)
  local hot, soonest, first, urgent = false, nil, nil, false
  for _, zn in ipairs(zones) do
    local t = inside(zn, o.x, o.y, o.z) and time_left(zn, o)
    if t ~= false then
      hot, urgent = true, urgent or zn.urgent == true
      -- one that has gone off already (t < 0) is still left, but is no hit to time a parry to: a
      -- landed missile's ring, kept a moment, read the next blast as "too late to parry"
      if t and t >= 0 and (not soonest or t < soonest) then soonest, first = t, zn end
    end
  end
  return hot, soonest, first, urgent
end

local function path_length(path)
  local len = 0
  for i = 2, #path do len = len + sqrt((path[i].x - path[i - 1].x) ^ 2 + (path[i].y - path[i - 1].y) ^ 2) end
  return len
end

-- Moving from `o` along `pts` (o first) at `v` units/s, REACT from now: the seconds until you are
-- out of every area for good, and whether each one is left before it hits. Each by its own time,
-- not the soonest: Bashdown's wave is at its edge 0.5 s after the slam, and held to the slam no
-- dash made it out. A wave (`grow`) is left by the time it is at its edge
local function way_out(o, pts, v)
  local out, gain, fail = REACT, false, false
  local slack = math.huge -- the least any area's hit is beaten by, also given back; huge if none says when
  for _, zn in ipairs(zones) do
    local t = time_left(zn, o)
    local d, exit, pending = 0, 0, false -- path length so far, and to the first point past the last one in `zn`
    -- each leg in 5 unit steps: held to the cell centres a walk left an area up to a cell late, so
    -- none read under 1 m (0.31 s), and 37 of 58 dashes were walks under 0.2 s short (2026-11-11)
    for i, p in ipairs(pts) do
      local q = pts[i - 1] or p
      local leg = sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2)
      local n = math.max(1, math.ceil(leg / 5))
      for s = 1, n do
        local f = s / n
        if inside(zn, q.x + (p.x - q.x) * f, q.y + (p.y - q.y) * f, q.z + (p.z - q.z) * f) then
          pending = true
        elseif pending then
          exit, pending = d + leg * f, false
        end
      end
      d = d + leg
    end
    if pending then exit = d end
    if exit > 0 and t ~= false then -- false: a shot already past you
      local time = REACT + exit / v
      out = math.max(out, time)
      if zn.grow then t = zn.at - S.now end
      -- one that has gone off already (t < 0) is no deadline left to meet, nor one to move for:
      -- the slam's area lingers a moment under its wave, which is still worth leaving
      if not t or t >= 0 and time <= t then gain = true elseif t >= 0 then fail = true end
      if t and t >= 0 then slack = math.min(slack, t - time) end
    end
  end
  return out, gain and not fail, slack
end

-- the way from `o` straight to (x, y) in 5 unit steps, counted back from its end: half-cell ones
-- rounded the way out up to 0.5 m long, 0.03 s on a 0.3 s Uppercut
local function straight(o, x, y)
  local dx, dy = x - o.x, y - o.y
  local len = sqrt(dx * dx + dy * dy)
  local pts = { o }
  if len < 1 then return pts end
  for s = len % 5, len + 0.01, 5 do pts[#pts + 1] = { x = o.x + dx / len * s, y = o.y + dy / len * s, z = o.z } end
  return pts
end

local function airborne()
  local ok, ground = pcall(HERO_LIB.is_on_ground, S.me)
  return ok and ground == false
end

-- a dash that gets you clear in time: one of the 8 key directions around the camera, cut short at a
-- wall (no shorter than DASH_MIN of it, and only when none runs its length), ending outside every area and crossing out of each before it hits at dash speed, the one
-- ending nearest the walk goal; else nil and why not. On the ground it ends on floor; in the air it
-- is the air dash, level at your height (it holds you up while it lasts)
local function dash_out(o, _, goal)
  local h = pinned()
  if h then return nil, "you are " .. h end
  local ok, stamina = pcall(HERO_LIB.get_stamina, S.me)
  if ok and tonumber(stamina) and tonumber(stamina) < 1 then return nil, "no stamina" end
  local air = airborne()
  local dist = (air and stat("EAirDashDistanceInMeters", AIR_DASH_DIST)
    or stat("EGroundDashDistanceInMeters", DASH_DIST)) * CFG.UNITS_PER_M
  local dur = air and stat("EAirDashDuration", AIR_DASH_TIME) or stat("EGroundDashDuration", DASH_TIME)
  -- the whole dash lasts `dur` (~0.7 s in game), but you are out as soon as you cross the edge
  local v = stat("EDashSpeedInMeters", nil) and speed_stat("EDashSpeedInMeters", 0) or dist / dur
  local yaw = math.rad(camera_yaw() or 0)
  local best, best_d, late, late_best, risky, risky_h, soon, soon_t
  for k = 0, 7 do
    local a = yaw + k * pi / 4
    local ux, uy = math.cos(a), math.sin(a)
    -- three traces, your middle and HULL to each side: one down the middle passes a corner you'd clip
    local f = 1
    for side = -1, 1 do
      local sx, sy = o.x - uy * HULL * side, o.y + ux * HULL * side
      f = math.min(f, fraction(Vector(sx, sy, o.z + KNEE), Vector(sx + ux * dist, sy + uy * dist, o.z + KNEE)))
    end
    local len = f >= 1 and dist or math.max(0, f * dist - CELL / 2) -- stopped short of a wall
    local x, y = o.x + ux * len, o.y + uy * len
    -- a dash a wall cuts under DASH_MIN of its length is one into the wall: not taken ("dash 1.9 m", 2026-11-16)
    local z = len >= dist * DASH_MIN and (air and o.z or floor_at(x, y, o.z))
    if z and not danger(x, y, z) then
      local time, ok, slack = way_out(o, straight(o, x, y), v)
      -- one a wall cuts short at all comes after every one that runs its length; of those, the
      -- one spot_score likes best, and of equals the one ending nearest the walk goal
      -- One out with under DASH_SLACK to spare isn't the weights' to pick: it comes after those
      -- with it, the soonest out first. Of 6 dashes the weights moved against hooks, 3 were out
      -- as the hook hit (0.27, 0.22, 0.34 s), 0.02-0.05 s after the soonest one (2026-11-17)
      local cut = f < 1 and CUT or 0
      local d = cut + (slack < DASH_SLACK and TIGHT + time or spot_score({ x = x, y = y, z = z })
        + 0.001 * (goal and sqrt((x - goal.x) ^ 2 + (y - goal.y) ^ 2) or -len))
      local h = hazard(x, y)
      if not ok then
        if not late or time < late then
          late, late_best = time, { x = x, y = y, z = z, time = time, dur = dur, v = v, air = air, late = true }
        end
      elseif h > 0 then -- by a turret or enemy hero: only if no dash ends clear of them
        if not risky_h or h < risky_h then
          risky, risky_h = { x = x, y = y, z = z, time = time, dur = dur, v = v, air = air, haz = h }, h
        end
      else
        local spot = { x = x, y = y, z = z, time = time, dur = dur, v = v, air = air }
        -- `soon`: the one out soonest, to set the one taken against (Debug Mode)
        if not soon_t or time + cut < soon_t then soon, soon_t = spot, time + cut end
        if not best_d or d < best_d then best, best_d = spot, d end
      end
    end
  end
  if best then
    best.over = soon ~= best and soon or nil
    return best
  end
  if risky then return risky end
  -- A parry holding off an area that will take you when it ends: the soonest dash out goes even if
  -- it may be late, as standing there is sure to be. Singularity took you 3 times of 8, each after
  -- the dash out was called 0.01-0.07 s late and none was tried
  if late_best and shielded then return late_best end
  local kind = air and "air dash" or "dash"
  if late then return nil, ("a%s %s gets out in %.2f s at the soonest"):format(air and "n" or "", kind, late) end
  return nil, ("no %.1f m %s ends clear of it"):format(dist / CFG.UNITS_PER_M, kind)
end

-- whether Counterspell is on its cooldown, and what the item says, for Debug Mode. Any of three
-- readings counts: HERO_LIB.is_ability_in_cd, can_be_executed's COOLDOWN, or is_ability_ready
-- saying no (it means "ready to use", which for a passive item may never track the cooldown).
-- get_cooldown is only logged: whether it is the time left or the full 23 s isn't documented
local function counter_down(item)
  local okc, in_cd = pcall(HERO_LIB.is_ability_in_cd, item)
  local okr, ready = pcall(HERO_LIB.is_ability_ready, item)
  local state = U.try(item, "can_be_executed")
  local states = Enum and Enum.AbilityExecuteState
  local down = okc and in_cd == true or states and state == states.COOLDOWN or okr and ready == false
  -- No reading answered (a whole sandbox session, 2026-11-12: "in_cd ?, can_be_executed nil, ready ?",
  -- and 8 parries tapped on its cooldown): then it is down for its cooldown from its last block,
  -- seen as its modifier_active coming on you (detect.lua). abs: curtime restarts on each map
  if not okc and not okr and state == nil and S.counter_blocked
    and math.abs(S.now - S.counter_blocked) < COUNTER_COOLDOWN then down = true end
  return down, ("in_cd %s, can_be_executed %s, ready %s, get_cooldown %s"):format(okc and tostring(in_cd) or "?",
    tostring(state), okr and tostring(ready) or "?", tostring(U.try(item, "get_cooldown")))
end

-- whether your parry (citadel_ability_melee_parry) is on its cooldown, and what it says, for Debug
-- Mode: a tap then brings nothing up. 4 heavy melees landed after such a tap, 3 of them 1.2-2.6 s
-- after another parry (2026-11-18). Only the two readings that name a cooldown count: is_ability_ready
-- may also say no while you attack or cast, which the tap lets go of
-- They read in a match (2026-11-18): in_cd true and get_cooldown 4.5 s as a parry comes up, counting
-- down, and given back by a parry that blocks.
-- can_be_executed 10 off cooldown: not usable now (mid ult, tossed up). A tap then brought it up 5
-- times of 15, against 19 of 20 at 0; tapped each tick until it read 0, it came up 5 times of 11 and
-- each time after the hit, so it is tapped as any other and only logged
local function parry_down()
  local ab = U.find_ability(S.me, "citadel_ability_melee_parry")
  if not ab then return false, "parry not found" end
  local okc, in_cd = pcall(HERO_LIB.is_ability_in_cd, ab)
  local state = U.try(ab, "can_be_executed")
  local states = Enum and Enum.AbilityExecuteState
  return okc and in_cd == true or state ~= nil and states ~= nil and state == states.COOLDOWN,
    ("in_cd %s, can_be_executed %s, get_cooldown %s"):format(okc and tostring(in_cd) or "?", tostring(state),
      tostring(U.try(ab, "get_cooldown")))
end

local counter_was -- Counterspell's last state as logged: "down", "ready" or "none"

-- Debug Mode: Counterspell's cooldown as it changes, with every reading, so one real block in a
-- real match shows which of them tracks it (a sandbox has no cooldowns)
local function log_counter()
  local item = ui.sp_debug:Get() and S.me and U.find_ability(S.me, "upgrade_counterspell")
  local down, detail = false, nil
  if item then down, detail = counter_down(item) end
  local now = not item and "none" or down and "down" or "ready"
  if not ui.sp_debug:Get() or now == counter_was then return end
  counter_was = now
  if item then U.log("dodge: Counterspell %s (%s)", down and "on cooldown" or "ready", detail) end
end

-- An escape spell or item you own that answers its name but nothing an ability does: Umbrella's
-- object for it has gone bad, and it reads "not ready" for good. After hero swaps in a sandbox
-- Warp Stone, Ethereal Shift and Counterspell all did, until the scripts were reloaded by hand
-- (2026-11-13). A notification asks you to reload, again every NOTIFY_GAP while it stays broken
-- in case you missed it: reloading by itself stalled the game ~1.7 s and could leave a movement
-- key stuck down. Looked for once a second
local NOTIFY_GAP = 20
-- game image files (pak01_dir.vpk): Umbrella's own icon for Counterspell named a file that isn't
-- there (icon_parry_svg.vtex_c), and a glyph number drew nothing (2026-11-13)
local WARN_IMAGE = "panorama/images/hud/icon_warning_png.vtex_c"
local stale_checked, stale_told = 0, -math.huge
local function notify_stale()
  if abs(S.now - stale_checked) < 1 or not S.me then return end
  stale_checked = S.now
  local items = { { key = "upgrade_counterspell", name = U.COUNTERSPELL.name, image = U.COUNTERSPELL.image } }
  for _, sp in ipairs(U.EVADE_SPELLS) do items[#items + 1] = sp end
  -- the debuff removal items (dispel.lua) go bad the same way
  for _, it in ipairs(U.DISPEL_ITEMS) do items[#items + 1] = it end
  for _, it in ipairs(items) do
    local ab = U.find_ability(S.me, it.key)
    if ab and not pcall(HERO_LIB.is_ability_ready, ab) and U.try(ab, "can_be_executed") == nil then
      if abs(S.now - stale_told) < NOTIFY_GAP then return end
      stale_told = S.now
      if Notification then
        -- the broken one's own icon, with a warning badge
        pcall(Notification, { primary_text = "Evade: reload scripts to fix " .. it.name .. ".",
          secondary_text = "There was a problem reading your item or spell.",
          primary_image = it.image or WARN_IMAGE, secondary_image = it.image and WARN_IMAGE or nil,
          duration = 8 })
      end
      U.log("dodge: %s no longer answers as an ability; asked you to reload the scripts", it.key)
      return
    end
  end
end

-- Counterspell (upgrade_counterspell) is passive: "your next parry protects you from the damage and
-- effects of enemy abilities and items" for SpellParryDuration. So a parry timed to the hit: only
-- with the item off cooldown and a hit time to aim at; else nil and why not
local function counterspell(_, t)
  local item = U.find_ability(S.me, "upgrade_counterspell")
  if not item then return nil, "no Counterspell" end
  -- its switch in the Escape Spells card's Items row; one that doesn't read counts as on
  local oks, on = pcall(function() return U.COUNTERSPELL.ui:Get(U.COUNTERSPELL.name) end)
  if oks and on == false then return nil, "Counterspell off" end
  if counter_down(item) then return nil, "Counterspell on cooldown" end
  -- a simulated block puts it down as a real one would: the item itself only goes down on a real hit
  if S.counter_until and S.now < S.counter_until then return nil, "Counterspell on cooldown (simulated)" end
  if S.parry and S.now < S.parry.to then return nil, "its parry is already up" end
  if parry_down() then return nil, "parry on cooldown" end
  if not t then return nil, "no hit time to parry at" end
  -- Tried until the hit itself, not held to the parry's own lag: Charged Shot is seen 0.03-0.11 s
  -- before it lands, and the parry was up 0.02-0.05 s after its tap. Of 10 with Counterspell, 3 seen
  -- 0.03-0.05 s off were called too late and hit; 6 of 7 tried were blocked (2026-11-10). A parry
  -- that blocks nothing costs the parry's ~1 s cooldown, not Counterspell's
  if t < 0 then return nil, "too late to parry" end
  return { item = item,
           window = tonumber(U.try(item, "get_scaled_property", "SpellParryDuration")) or COUNTER_WINDOW,
           cooldown = tonumber(U.try(item, "get_scaled_property", "AbilityCooldown")) or COUNTER_COOLDOWN }
end

local BLINK_DIRS = 16 -- ways round you a spot is looked for

-- your hero's evade spell cast at a spot clear of every area: of BLINK_DIRS ways at its range, cut
-- short at a wall, the one ending nearest the walk goal. Every area you stand in has to hit after
-- the flight starts: you are untargetable from then, and at the clear spot after. Else nil and why not
-- One that blocks (`block`) is cast where you stand, if the soonest hit `t` has a time and is after its cast
local function spell_out(sp, ab, o, t, goal, targeted)
  -- its switch in the Escape Spells card; one that doesn't read counts as on
  local oks, on = pcall(function() return sp.ui:Get(sp.name) end)
  if oks and on == false then return nil, sp.name .. " off" end
  local okr, ready = pcall(HERO_LIB.is_ability_ready, ab)
  if not okr or ready ~= true then
    -- Debug Mode: every reading of it and the name found, to tell a cooldown from a wrong reading
    if not ui.sp_debug:Get() then return nil, sp.name .. " not ready" end
    return nil, ("%s not ready (%s, found as %s)"):format(sp.name, select(2, counter_down(ab)), tostring(U.try(ab, "get_name")))
  end
  -- One with a `danger` floor is kept for spells of that danger level (1 to 5, spells.lua) or
  -- worse: an area you stand in, or (`targeted`) a spell cast at you. One with `cc` (Unstoppable) is
  -- also kept for spells that stun, sleep, root, silence or disarm (`cc` in spells.lua)
  if sp.danger then
    local found
    for _, zn in ipairs(targeted and targets or zones) do
      if level(zn) >= sp.danger and (not sp.cc or zn.cc) and (targeted or inside(zn, o.x, o.y, o.z)) then found = true break end
    end
    if not found then
      return nil, ("%s kept for danger %d+ %sspells"):format(sp.name, sp.danger, sp.cc and "crowd control " or "")
    end
  end
  if sp.up then
    -- flying up loses no spell that follows you
    if targeted then return nil, sp.name .. " loses no spell cast at you" end
    -- its key again ends it: never pressed while it runs
    if U.has_modifier(S.me, sp.key) then return nil, sp.name .. " already up" end
  end
  -- a flight goes nowhere while you are held; one that blocks where you stand still goes when rooted
  local h = pinned()
  if h == "stunned" or h and not sp.block then return nil, ("%s: you are %s"):format(sp.name, h) end
  if sp.block then
    if not t then return nil, "no hit time for " .. sp.name end
    if t < sp.cast + wind then return nil, "too late for " .. sp.name end
    return { x = o.x, y = o.y, z = o.z, key = sp.key, name = sp.name, cast = sp.cast, dur = sp.dur, block = true, up = sp.up, cc = sp.cc }
  end
  -- one that leaves you targetable (`solid`: Warp Stone) loses no spell that follows you
  if targeted and sp.solid then return nil, sp.name .. " loses no spell cast at you" end
  local lead = sp.cast + wind
  -- `due`: something is still to hit. An area that has gone off, drawn a moment longer, is nothing
  -- to fly from: Warp Stone went 0.12 s after a blast that had already landed
  local due = targeted
  for _, zn in ipairs(zones) do
    local t = inside(zn, o.x, o.y, o.z) and time_left(zn, o)
    if t and t >= 0 and t < lead then return nil, ("%s flies in %.2f s at the soonest"):format(sp.name, lead) end
    due = due or t == nil or t and t >= 0
  end
  if not due then return nil, sp.name .. ": nothing left to fly from" end
  -- 5% short of it, so the spot aimed at is in range; one that goes its whole range whatever is
  -- aimed at (`solid`: Warp Stone) is checked where it ends
  local dist = sp.range * CFG.UNITS_PER_M * (sp.solid and 1 or 0.95)
  local best, best_d, risky, risky_h, plain, plain_d
  for k = 0, BLINK_DIRS - 1 do
    local a = k * 2 * pi / BLINK_DIRS
    local ux, uy = math.cos(a), math.sin(a)
    local f = fraction(Vector(o.x, o.y, o.z + KNEE), Vector(o.x + ux * dist, o.y + uy * dist, o.z + KNEE))
    local len = f >= 1 and dist or math.max(0, f * dist - CELL / 2) -- stopped short of a wall
    local x, y = o.x + ux * len, o.y + uy * len
    local z = floor_at(x, y, o.z)
    if z and not danger(x, y, z) then
      local spot = { x = x, y = y, z = z, key = sp.key, name = sp.name, cast = sp.cast, dur = sp.dur, click = sp.click }
      local tie = 0.001 * (goal and sqrt((x - goal.x) ^ 2 + (y - goal.y) ^ 2) or -len)
      local d = spot_score(spot) + tie
      local h = hazard(x, y)
      if h > 0 then -- by a turret or enemy hero: only if no spot is clear of them
        if not risky_h or h < risky_h then risky, risky_h, spot.haz = spot, h, h end
      else
        -- `plain`: the one taken with every weight at 0, to set the one taken against (Debug Mode)
        if not plain_d or tie < plain_d then plain, plain_d = spot, tie end
        if not best_d or d < best_d then best, best_d = spot, d end
      end
    end
  end
  if best then best.over = plain ~= best and plain or nil end
  if best or risky then return best or risky end
  return nil, ("no %s spot within %.1f m is clear of it"):format(sp.name, dist / CFG.UNITS_PER_M)
end

-- each escape spell you own (U.EVADE_SPELLS, your hero's before an item), until one gets out.
-- Against an area they come in two passes, Counterspell between them: those kept for last (`late`
-- rows: Ethereal Shift, the longer cooldown) only with `late`. Against a spell cast at you, all
local function blink_out(o, t, goal, targeted, late)
  local whys = {}
  for _, sp in ipairs(U.EVADE_SPELLS) do
    local ab = (targeted or (sp.late or false) == (late or false)) and U.find_ability(S.me, sp.key)
    if ab then
      local spot, why = spell_out(sp, ab, o, t, goal, targeted)
      if spot then return spot end
      whys[#whys + 1] = why
    end
  end
  if late and #whys == 0 then return nil end -- none kept for last: nothing to say
  return nil, #whys > 0 and table.concat(whys, ", ") or "no evade spell"
end

-- the ways out once walking is too slow, tried in turn, cheapest first: each gets (o, t, goal) and
-- gives a plan or nil and why not
local ESCAPES = {
  { mode = "dash", try = dash_out },
  { mode = "spell", try = blink_out },
  { mode = "counterspell", try = counterspell },
  { mode = "spell", try = function(o, t, goal) return blink_out(o, t, goal, false, true) end },
}

local function secs(t) return t and ("%.2f s"):format(t) or "no hit time" end

-- a spell cast at you, `t` from hitting: no walk or dash gets out of it, so only what blocks it is
-- tried: Counterspell, else your hero's escape spell, pressed so the hit lands while its flight has
-- you untargetable (`cast`, in E.steer); else nothing is sent. Planned again on the REPLAN timer,
-- and kept while its parry is up
local function plan_block(o, t)
  local p = S.dodge
  if p and p.targeted and (p.parried and S.now < p.parry_until or S.now - p.at < REPLAN) then return end
  local cs, why = counterspell(o, t)
  local sp, why_sp
  if not cs then
    sp, why_sp = blink_out(o, t, nil, true)
    why = why .. ", " .. (why_sp or "")
  end
  p = { targeted = true, t = t, at = S.now, from = o, cells = {}, counterspell = cs, spell = sp,
        mode = cs and "counterspell" or sp and "spell" or "none", why = why and ("cast at you, " .. why) }
  -- for the drawing: nothing is walked
  if sp and not sp.block then p.goal, p.path, p.k = sp, { { x = o.x, y = o.y, z = o.z }, sp }, 2 end
  S.dodge = p
  if ui.sp_debug:Get() and (abs(S.now - logged_at) > 0.5 or p.mode ~= logged_mode) then
    logged_at, logged_mode = S.now, p.mode
    U.log("dodge: %s, cast at you, hits in %s", cs and "counterspell" or sp and (sp.name .. ", timed to the hit")
      or ("no escape (" .. why .. ")"), secs(t) .. (wind > 0 and (", %.2f s counted to let go of your wind-up"):format(wind) or ""))
  end
end

-- a Tuning slider's value, or `default` when it doesn't read
local function tuned(k, default)
  local ok, v = pcall(function() return ui[k]:Get() end)
  return ok and tonumber(v) or default
end

-- the hazards as they stand, and what spot_score weighs; asked before each search
local TURRET_ITEM = { guardian = "Guardians", walker = "Walkers", patron = "Patron" }
-- each turret's attack range, m (deadlock.wiki): a guardian shot you 11.8-14.4 m off (2026-11-10).
-- shortcut: the Patron's isn't listed; taken as a guardian's until one is measured
local TURRET_RANGE = { guardian = 34, walker = 24, patron = 34 }
-- the share of an enemy turret's range a dodge keeps out of. shortcut: not measured, midway between
-- the 50% and 100% the Turret Range Scale slider it replaces spoke of; at 100% a guardian's 34 m
-- took in all the search reaches (14 m), leaving no way round it to pick
local TURRET_KEEP = 0.75
local POST_NEAR = 8 * CFG.UNITS_PER_M -- a guardian or walker of yours this near is where you are, not the way back
local function unit(x, y)
  local len = sqrt(x * x + y * y)
  if len < 1 then return 0, 0 end
  return x / len, y / len
end
local function aggressive()
  local ok, down = pcall(function() return ui.sp_aggro:IsDown() end)
  return ok and down == true
end
-- the way you are going, for ties: your run, else toward the spot the last plan went for
local function pick_lean(o, prev)
  local hx, hy = 0, 0
  if motion and motion.x * motion.x + motion.y * motion.y > MOVING * MOVING then
    hx, hy = motion.x, motion.y
  elseif prev and prev.goal then
    hx, hy = prev.goal.x - o.x, prev.goal.y - o.y
  end
  local len = sqrt(hx * hx + hy * hy)
  lean = not toward and len > 1 and { x = hx / len, y = hy / len } or nil
end

local function pick_hazards(o)
  local def = CFG.DEFAULTS
  local hd = CFG.HERO_KEEP * CFG.UNITS_PER_M
  hazards, toward, home, friends, eyes = {}, nil, nil, {}, {}
  -- twice the slider: at 0.5 a unit of Retreat or Team is worth a unit of a longer way out
  for _, k in ipairs({ "retreat", "team", "cover", "momentum" }) do
    weight[k] = 2 * tuned("sp_" .. k, def["sp_" .. k])
  end
  local me = U.handle(S.me)
  if aggressive() then
    local best
    for _, u in ipairs(U.units(ui.sp_debug:Get())) do
      local q = u.kind == "hero" and not u.mine and u.h ~= me and U.try(u.e, "get_origin")
      local d = q and (q.x - o.x) ^ 2 + (q.y - o.y) ^ 2
      if d and (not best or d < best) then best, toward = d, q end
    end
    return
  end
  local sx, sy, base = 0, 0, nil -- the enemy heroes in sight, summed, and your Patron
  local posts = {} -- your guardians and walkers
  local outnumbered = -1 -- enemy heroes within FIGHT, less your side's there: you and each ally hero
  for _, u in ipairs(U.units(ui.sp_debug:Get())) do
    local item = TURRET_ITEM[u.kind]
    local q = u.h ~= me and (u.kind == "hero" or item) and U.try(u.e, "get_origin")
    if q and u.kind == "hero" and (q.x - o.x) ^ 2 + (q.y - o.y) ^ 2 < FIGHT * FIGHT then
      outnumbered = outnumbered + (u.mine and -1 or 1)
    end
    if not q then
    elseif u.mine then
      if u.kind == "patron" then
        base = q
      elseif u.kind == "hero" then
        friends[#friends + 1] = { x = q.x, y = q.y, keep = TEAM_KEEP, far = TEAM_FAR }
      else
        posts[#posts + 1] = q
        if u.kind == "walker" then
          friends[#friends + 1] = { x = q.x, y = q.y, keep = 0, far = TURRET_RANGE.walker * CFG.UNITS_PER_M }
        end
      end
    else
      local r = u.kind == "hero" and hd
        or ticked("sp_turrets", item) and TURRET_RANGE[u.kind] * TURRET_KEEP * CFG.UNITS_PER_M
      if r and r > 0 then hazards[#hazards + 1] = { x = q.x, y = q.y, r = r, kind = u.kind } end
      if u.kind == "hero" and (q.x - o.x) ^ 2 + (q.y - o.y) ^ 2 < SIGHT * SIGHT then
        eyes[#eyes + 1] = Vector(q.x, q.y, q.z + CFG.HEAD)
        sx, sy = sx + q.x, sy + q.y
      end
    end
  end
  -- the way back: toward `back`, the nearest of your guardians and walkers behind you (nearer your
  -- Patron than you are; any, if it doesn't read), else your Patron. A straight line to the Patron
  -- from a side lane ran across the map, not back down the lane. Not one within POST_NEAR: you are
  -- at it, and the next one back is the way. Only with none of them to read is it away from the
  -- middle of the enemy heroes in sight. The two were added until 2026-11-17, and with the enemy
  -- between you and your base (they cancel) it was away from him alone: a dash went 9.9 m toward
  -- his guardian, over one out sooner, for "retreat +14.7 m"
  local function d2(a, b) return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 end
  local back = base
  for _, q in ipairs(posts) do
    if d2(q, o) > POST_NEAR * POST_NEAR and (not base or d2(q, base) < d2(o, base))
      and (not back or d2(q, o) < d2(back, o)) then back = q end
  end
  local hx, hy = 0, 0
  if back then
    hx, hy = unit(back.x - o.x, back.y - o.y)
  elseif #eyes > 0 then
    hx, hy = unit(o.x - sx / #eyes, o.y - sy / #eyes)
  end
  if hx ~= 0 or hy ~= 0 then home = { x = hx, y = hy } end
  home_scale = math.min(3, 1 + (low_health and 1 or 0) + 0.5 * math.max(0, outnumbered))
  weight.retreat = weight.retreat * home_scale
end

-- on_frame: plan while you stand in danger, using the areas drawn last frame. Walk if the path gets
-- you out of each area before it hits; else dash if one does; else nothing (mode "none"): an
-- input that can't save you is wasted
function E.update()
  local def = CFG.DEFAULTS
  E.COUNTER_LEAD = tuned("sp_parry_lead", def.sp_parry_lead)
  REPLAN = tuned("sp_replan", def.sp_replan)
  DODGE_GAP = tuned("sp_dodge_gap", def.sp_dodge_gap)
  MARGIN = tuned("sp_margin", def.sp_margin) * CFG.UNITS_PER_M
  -- curtime restarts on each map: a dodge's end or a parry timed on the last one would hold every
  -- dodge, dash and Counterspell off until the new clock got past it
  if dodge_ended > S.now then dodge_ended = -math.huge end
  if S.parry and S.parry.from > S.now then S.parry, S.counter_until = nil, nil end
  pick_zones()
  -- after pick_zones: wind_up asks dire_now, which reads this frame's zones and low_health (Only Dangerous)
  wind = E.wind_up()
  -- Reaction Time no lower than its slider's 0.1 s: a setting saved at 0 broke the dodge
  REACT = math.max(MIN_REACT, tuned("sp_react", def.sp_react)) + wind
  E.REACT = REACT
  log_counter()
  notify_stale()
  -- A Counterspell parry that is up: an area with no hit time of its own takes you as the parry
  -- ends, so that is its hit time while it lasts. Singularity's pull lasts its whole 2.75 s
  -- channel: 5 of 5 parries blocked it, and it took you 0.85-0.95 s later as each ran out. Its
  -- window counts from when it is up, PARRY_LAG after the tap: the pull came 0.85-0.86 s after it
  local shield = S.parry and S.now < S.parry.to + E.PARRY_LAG and S.parry.to + E.PARRY_LAG
  shielded = shield
  if shield then
    for _, zn in ipairs(zones) do if not zn.at and not zn.speed then zn.at = shield end end
  end
  local o = S.me and (ui.sp_dodge:Get() or ui.sp_dodge_debug:Get()) and U.try(S.me, "get_origin")
  for _, zn in ipairs(zones) do
    if zn.kind == "cone" or zn.kind == "lane" then
      local yaw = zn.kind == "cone" and zn.yaw or atan(zn.by - zn.y, zn.bx - zn.x)
      local was = last_area and last_area.zn.kind == zn.kind and S.rt - last_area.rt <= 0.3 and last_area
      local hit = o and inside(zn, o.x, o.y, o.z)
      -- of several in a frame the one you stand in is kept, and `inn` is when you last stood in it:
      -- the last one drawn, whoever's, was reported at every loss of health, 470 lines a match for
      -- lanes up to 60 m off (2026-11-28)
      if hit or not (was and was.rt == S.rt and was.hit) then
        last_area = { zn = zn, rt = S.rt, yaw = yaw, yaw0 = was and was.yaw0 or yaw, hit = hit,
                      inn = hit and S.rt or was and was.inn }
      end
    end
  end
  -- your run, from where you were 0.1 s ago (none after a gap: a respawn or a reload)
  if o and (not track or S.rt - track.rt >= 0.1) then
    local dt = track and S.rt - track.rt
    motion = dt and dt < 0.5 and { x = (o.x - track.x) / dt, y = (o.y - track.y) / dt } or nil
    track = { x = o.x, y = o.y, rt = S.rt }
    E.motion, E.track = motion, track
  end
  -- Debug Mode, once per dash, DASH_CHECK after the tap: whether it went, how fast and which way.
  -- From origins: get_velocity reads in local space, so it can't give the direction
  if E.last_dash and o and S.rt - E.last_dash.rt >= (shielded and DASH_RETRY or DASH_CHECK) then
    local d = E.last_dash
    E.last_dash = nil
    local okd, dashing = pcall(HERO_LIB.is_any_dashing, S.me)
    -- A dash that didn't go is tapped again, not waited out for its whole length: a parry roots
    -- you, and the one dash tapped 0.2 s into each Singularity parry moved you 0.0 m, then nothing
    -- was tried until the pull had you (2 of 2, 2026-11-10)
    local p = S.dodge
    if okd and dashing == false and p and p.dashed then p.dashed, p.dash_until, p.at = nil, nil, -math.huge end
    if ui.sp_debug:Get() then
      local dx, dy = o.x - d.x, o.y - d.y
      local moved, el = sqrt(dx * dx + dy * dy), S.rt - d.rt
      local off = moved > 1 and math.deg(abs((atan(dy, dx) - atan(d.to.y - d.y, d.to.x - d.x) + pi) % (2 * pi) - pi))
      -- how far into a parry it was tapped: when a parry lets you dash again
      local parry = S.parry and d.t - S.parry.from < S.parry.to - S.parry.from + 0.5
        and (", tapped %.2f s into a parry"):format(d.t - S.parry.from) or ""
      U.log("dodge: dash check after %.2f s: moved %.1f m (%.1f m/s, walking is %.1f), %s off its way, dashing %s%s",
        el, moved / CFG.UNITS_PER_M, moved / el / CFG.UNITS_PER_M, speed_stat("EMaxMoveSpeed", WALK_SPEED)
        / CFG.UNITS_PER_M, off and ("%.0f deg"):format(off) or "?", okd and tostring(dashing) or "?", parry)
    end
  end
  -- a spell cast at you comes first: only a block helps against it
  local tt
  for _, zn in ipairs(o and targets or {}) do
    local left = zn.at and zn.at - S.now
    -- one that has landed (left < 0), still drawn a moment, is no hit to time, as in `threat`
    if left and left >= 0 and (not tt or left < tt) then tt = left end
  end
  -- Debug Mode: each loss of health, so the log alone says what got through
  local hp = ui.sp_debug:Get() and S.me and tonumber((select(2, pcall(HERO_LIB.get_health, S.me))))
  if hp and last_hp and hp < last_hp - 0.5 then
    U.log("you lost %.0f health, %.0f left", last_hp - hp, hp)
    -- a big hit (not a burn's tick): what enemies did before it, to find a tell for what isn't drawn
    if last_hp - hp >= BIG_HIT then
      local seen = {}
      for _, r in ipairs(S.recent or {}) do
        local age = S.now - r.t
        if age >= 0 then
          seen[#seen + 1] = ("%s%s -%.2f s"):format(r.what, r.h and "" or " (no owner)", age)
        end
      end
      if #seen > 0 then U.log("  before it, from enemies: %s", table.concat(seen, ", ")) end
    end
    -- in a cone or lane that was just up: how deep in it you stood, and whether its caster turned it
    -- only one you stood in (Safety Margin and all) within the last 0.3 s
    local c = o and last_area and last_area.inn and S.rt - last_area.inn < 0.3 and last_area
    if c then
      local zn, m = c.zn, CFG.UNITS_PER_M
      local dx, dy = o.x - zn.x, o.y - zn.y
      local function deg(a) return math.deg(abs((a + pi) % (2 * pi) - pi)) end
      if zn.kind == "cone" then
        U.log("  %s cone: you %.1f m from its caster (reach %.1f), %.0f deg off its aim (half %.0f); it turned %.0f deg since first seen",
          zn.name or "a", sqrt(dx * dx + dy * dy) / m, zn.r / m, deg(atan(dy, dx) - zn.yaw), math.deg(zn.half), deg(c.yaw - c.yaw0))
      else
        local ex, ey = zn.bx - zn.x, zn.by - zn.y
        local len = math.max(1, sqrt(ex * ex + ey * ey))
        -- the margin said too: read without it, a hit 0.8 m off a 0.6 m lane looked like one outside it
        U.log("  %s lane: you %.1f m off its middle (half-width %.1f, dodged to %.1f), %.1f m along it of %.1f; it turned %.0f deg since first seen",
          zn.name or "a", abs(dx * ey - dy * ex) / len / m, zn.r / m, (zn.r + MARGIN) / m,
          (dx * ex + dy * ey) / len / m, len / m, deg(c.yaw - c.yaw0))
      end
    end
  end
  last_hp = hp
  local hot, t, urgent = false, nil, false
  local tz -- the area that hits soonest, for what may answer it
  if o then hot, t, tz, urgent = threat(o) end
  -- unless an area you stand in hits sooner: Chain Gang's pull is 2.8 s off, and he slams you meanwhile
  -- Dodge Interval: once a dodge has ended, a new one waits this long
  if not S.dodge and S.now - dodge_ended < DODGE_GAP then return end
  local p = S.dodge
  -- An evade spell that was cast runs its course, its cast time and its flight: nothing is planned
  -- over it. From the press, not until a time: curtime restarts on each map
  -- One that only holds crowd control off (`cc`: Unstoppable) waits its cast time alone: its damage
  -- still lands, and held for its 5.5 s a blast 2 s after its press got no plan at all
  if p and p.cast_at then
    local el = abs(S.now - p.cast_at)
    local moved = o and sqrt((o.x - p.from.x) ^ 2 + (o.y - p.from.y) ^ 2) / CFG.UNITS_PER_M
    if el < p.spell.cast + (p.spell.cc and 0 or p.spell.dur) then
      -- Debug Mode, once: when you left the spot you cast from, which is its real cast time
      if ui.sp_debug:Get() and not p.flew and moved and moved > 1 then
        p.flew = true
        U.log("dodge: %s left %.2f s after its press (planned on %.2f s)", p.spell.name, el, p.spell.cast)
      end
      return
    end
    if ui.sp_debug:Get() and not p.landed and o and not p.spell.block then
      p.landed = true
      U.log("dodge: %s check after %.2f s: moved %.1f m, %.1f m from the spot aimed at", p.spell.name, el, moved,
        sqrt((o.x - p.spell.x) ^ 2 + (o.y - p.spell.y) ^ 2) / CFG.UNITS_PER_M)
    end
  end
  if tt and not (hot and t and t < tt) then
    -- With nothing to block it (no Counterspell, or it is down), an area you stand in is still left:
    -- held to the block, Evade stood in a trap for the 2.1 s of a Death Slam it had no answer to
    local parrying = p and p.targeted and p.parried and S.now < p.parry_until
    if not hot or parrying or counterspell(o, tt) or blink_out(o, tt, nil, true) then return plan_block(o, tt) end
  end
  -- A dash under way runs its course, in an area or not: Apollo's lane left you for a frame as he
  -- turned, and the plan that came after tapped the dash again 0.03-0.06 s later (2 dashes of 5)
  if p and p.dashed and S.now < p.dash_until then
    -- Unless an area hits before the dash is out of it: then a block, if there is one. Apollo let
    -- go on you mid-dash, 0.5 m off his aim; the dash ran its course and the stab took 65
    -- Its reaction time is spent once it is tapped: counted again, every dash planned with less than
    -- that to spare read as failing as it began, and was parried, the parry stopping it (3 of 3
    -- Charged Shots). Let run, such dashes got out: 6 of 6 with 0.00-0.07 s to spare (2026-11-10)
    local react = REACT
    REACT = math.max(0, REACT - (S.now - (p.dashed_at or S.now)))
    local made = select(2, way_out(o, straight(o, p.dash.x, p.dash.y), p.dash.v))
    REACT = react
    local cs = hot and t and not p.parried and not made and counterspell(o, t)
    if cs then
      p.mode, p.counterspell, p.t, p.at = "counterspell", cs, t, S.now
      p.dashed, p.dash_until, p.goal, p.path = nil, nil, nil, nil
      if ui.sp_debug:Get() then U.log("dodge: counterspell mid-dash, hits in %s", secs(t)) end
    end
    return
  end
  if not hot then
    -- Debug Mode: how the dodge went against its first plan (`run`), which the plan lines alone
    -- don't say: a match's 57 walks couldn't be told made from missed (2026-11-28). The health is
    -- all you lost meanwhile, bullets too
    local r = S.dodge and S.dodge.run
    if r and o and ui.sp_debug:Get() then
      U.log("dodge over after %.2f s, %s, %.1f m from where it began; first plan %s%s, hit due in %s; %d plan(s), the last %s%s",
        S.now - r.at, #zones > 0 and ("%d area(s) still up, none on you"):format(#zones) or "its areas gone",
        sqrt((o.x - r.x) ^ 2 + (o.y - r.y) ^ 2) / CFG.UNITS_PER_M, r.mode,
        r.plan and " out in " .. secs(r.plan) or "", secs(r.t), r.n, S.dodge.mode,
        hp and r.hp and (", %.0f health lost"):format(math.max(0, r.hp - hp)) or "")
    end
    -- a plan that sent nothing ("none") was no dodge: no interval after it
    if S.dodge and S.dodge.mode ~= "none" then dodge_ended = S.now end
    S.dodge = nil
    return
  end
  -- Debug Mode, once: your hero's stats as read, raw, for the walk and dash times
  if ui.sp_debug:Get() and not stats_logged then
    stats_logged = true
    local ok, stamina = pcall(HERO_LIB.get_stamina, S.me)
    U.log("dodge stats (raw): EMaxMoveSpeed %s, EGroundDashDistanceInMeters %s, EGroundDashDuration %s, "
      .. "EAirDashDistanceInMeters %s, EAirDashDuration %s, EDashSpeedInMeters %s, stamina %s",
      tostring(stat("EMaxMoveSpeed")), tostring(stat("EGroundDashDistanceInMeters")),
      tostring(stat("EGroundDashDuration")), tostring(stat("EAirDashDistanceInMeters")),
      tostring(stat("EAirDashDuration")),
      tostring(stat("EDashSpeedInMeters")), ok and tostring(stamina) or "?")
  end
  -- So does a Counterspell parry, whatever plan stands: what hits while it holds is blocked. Only
  -- an area that outlasts it is left the way out of while it holds (Evade stood still through 5
  -- Singularity parries, and was taken each time). Held to the parry plan alone, the frame between
  -- Kinetic Pulse's wind-up and its wave dropped that plan, and 4 parried waves were then dashed
  -- from, "late", 4 to 5 taps each (2026-11-10)
  if shield and not (hot and t and t >= shield - S.now - 1e-6) then return end
  -- search again on a timer, as the areas move, or at once if the spot it heads for turned unsafe
  -- (a plan for a spell cast at you isn't one for this area: search now), or if a plan made with no
  -- hit time now has one: Apollo's stab lands 0.1 s after he lets go, inside the timer
  -- A plan that gave areas up (`gave`) is checked against the rest alone, as they are drawn now
  if p and not p.targeted and S.now - p.at < REPLAN and (p.t or p.gave or not t)
    and not (p.goal and danger(p.goal.x, p.goal.y, p.goal.z, p.gave and less(zones, p.gave))) then return end
  local prev = p
  pick_hazards(o)
  pick_lean(o, prev)
  local slow, hold, crawl
  -- the walk, dash or escape out of the areas in `zones`, the soonest of them hitting in `t`
  local function plan_once(t, tz, urgent)
    local p = search(o)
    local speed
    speed, slow, crawl = walk_speed()
    crawl = crawl and speed
    hold = pinned()
    local walk_ok = not hold and p.goal and select(2, way_out(o, p.path, speed))
    p.t = t
    -- the way spot_score likes best too slow: the nearest way out clear of hazards
    if not hold and not walk_ok and p.first and p.first ~= p.goal then
      local path = path_to(p.first)
      if select(2, way_out(o, path, speed)) then p.goal, p.path, walk_ok = p.first, path, true end
    end
    -- the way round a hazard too slow to get out of the spell in time: the nearest way out
    if not hold and not walk_ok and p.near and p.near ~= p.goal then
      local path = path_to(p.near)
      if select(2, way_out(o, path, speed)) then p.goal, p.path, walk_ok = p.near, path, true end
    end
    p.walk = p.goal and path_length(p.path) / speed + REACT
    -- An `urgent` area (a charge he can let go of any moment, with no hit time to hold it to) is left
    -- the fastest way there is: a dash before a walk. Timed to one guessed release, Apollo's lane read
    -- as too late for anything once the guess had passed, and you stood in it for the rest of the charge
    -- So is one you are in the air over: your walking speed doesn't hold there, and the air dash does.
    -- shortcut: air strafing is never planned for itself, only walked when no dash or parry answers
    -- A walk that beats the hit by under WALK_SLACK gives way to a dash, if one gets out (not to a
    -- spell or a parry): 7 hooks of 27 caught you, each after a walk planned 0.11 s or less ahead of
    -- the hit, the shot then coming a little off its wind-up's aim; no dash was caught (2026-11-16)
    -- Tuning, Escape Spells: Activation Time. A hit that close gets an escape spell before any walk
    -- or dash, its switch and danger floor as ever; with no hit time, or none to cast, as Undodgeable
    local act = t and tuned("sp_escape_mode", def.sp_escape_mode) == 1 and t <= tuned("sp_escape_time", def.sp_escape_time)
      and (blink_out(o, t, p.goal) or blink_out(o, t, p.goal, false, true))
    -- Not a walk already under way to a spot still safe: the search counts its reaction time again, so its
    -- slack shrinks each refresh, and a walk planned 0.26 s ahead of a Gloom Bomb was dashed 0.16 s in
    -- with 0.11 s to spare, a dash spent on a walk that was making it (2026-11-17, 3 of 6 throws)
    local walking = prev and prev.mode == "walk" and prev.goal and not danger(prev.goal.x, prev.goal.y, prev.goal.z)
    local quick = not act and walk_ok and not walking and not urgent and not airborne() and t and p.walk + WALK_SLACK > t
      and dash_out(o, t, p.goal)
    if act then
      p.mode, p.spell = "spell", act
      if act.block then p.goal, p.path = nil, nil else p.goal, p.path = act, { { x = o.x, y = o.y, z = o.z }, act } end
    elseif quick and not quick.late then -- a late dash (`dash_out`, a parry up) never over a walk that makes it
      p.mode, p.dash, p.goal, p.path = "dash", quick, quick, { { x = o.x, y = o.y, z = o.z }, quick }
    elseif walk_ok and not urgent and not airborne() then
      p.mode = "walk"
    else
      local whys = {}
      for _, e in ipairs(ESCAPES) do
        local d, why = e.try(o, t, p.goal)
        if d then
          p.mode, p[e.mode] = e.mode, d
          break
        end
        whys[#whys + 1] = why
      end
      p.why = table.concat(whys, ", ")
      if p.mode == "spell" and p.spell.block then
        p.goal, p.path = nil, nil -- it is blocked where you stand: no walking
      elseif p.mode == "dash" or p.mode == "spell" then
        p.goal, p.path = p[p.mode], { { x = o.x, y = o.y, z = o.z }, p[p.mode] }
      elseif p.mode == "counterspell" then
        if tz and tz.lingers then
          p.lead = math.min(E.COUNTER_LEAD, LINGER_LEAD) -- walked out along the path until the parry
        else
          p.goal, p.path = nil, nil -- it is blocked where you stand: no walking
        end
      else
        p.mode = walk_ok and "walk" or "none" -- an urgent area with no dash to give: walked
      end
    end
    return p
  end
  p = plan_once(t, tz, urgent)
  -- A walk under way that the new search calls too late is kept on, not stopped: the search counts
  -- your reaction time again on a walk already moving, and its "no escape" let go of the keys 0.17 s
  -- in, 0.9 m off a hook lane 0.8 m half-wide and on the way out of it (2026-11-10)
  if p.mode == "none" and not hold and prev and prev.mode == "walk" and prev.goal
    and not danger(prev.goal.x, prev.goal.y, prev.goal.z) then
    prev.at, prev.t = S.now, t
    if ui.sp_debug:Get() then U.log("dodge: walk kept on, a new one reads as too late (%s)", p.why or "") end
    return
  end
  -- No way out of every area: some are given up and the rest planned for, until something gets out
  -- of them (after ezEvade, which ranks spots by the worst level they leave you in). In turn:
  -- the least dangerous, a `rank` at a time, everywhere: the way out may run through one;
  -- then, the worst you stand in being one nothing gets out of, each of that rank alone (the sooner
  -- hit first: the harder to leave), then all of them, and so on down, each time with the least
  -- dangerous given up as above. Only areas you stand in are given up from the worst down: a way
  -- out never ends in a worse area than the one it leaves
  -- shortcut: GIVE_TRIES searches at most, each as dear as the first; three or more areas you
  -- stand in may run out of tries before the one way out is tried. Raise it if Debug Mode shows it
  if p.mode == "none" then
    local all, ranks, seen, mine = zones, {}, {}, {}
    for _, zn in ipairs(all) do
      local r = rank(zn)
      if not seen[r] then seen[r], ranks[#ranks + 1] = true, r end
      if inside(zn, o.x, o.y, o.z) and time_left(zn, o) ~= false then mine[#mine + 1] = zn end
    end
    table.sort(ranks)
    table.sort(mine, function(a, b)
      if rank(a) ~= rank(b) then return rank(a) > rank(b) end
      return (time_left(a, o) or math.huge) < (time_left(b, o) or math.huge)
    end)
    local tries, out, on = 0, {}, false -- `out`: the areas you stand in given up from the worst down
    -- plans for the areas of each rank and over in turn, up to rank `cap`, less those in `out`;
    -- true once the search is over: a plan found (`p`), a walk kept on (`on`) or no tries left
    local function floors(cap)
      for _, floor in ipairs(ranks) do
        if floor > cap then break end
        local gave = {}
        zones = {}
        for _, zn in ipairs(all) do
          local list = (rank(zn) < floor or out[zn]) and gave or zones
          list[#list + 1] = zn
        end
        local hot, t2, tz2, urgent2 = threat(o)
        if not hot then break end -- you stand in none of the rest: nothing to leave
        if #gave > 0 then
          if tries == GIVE_TRIES then return true end
          tries = tries + 1
          local q = plan_once(t2, tz2, urgent2)
          -- a walk under way out of these that the new search calls too late is kept on, as above
          on = q.mode == "none" and not hold and prev and prev.mode == "walk" and prev.goal
            and not danger(prev.goal.x, prev.goal.y, prev.goal.z)
          if on then q = prev end
          if q.mode ~= "none" then
            if ui.sp_debug:Get() and (on or abs(S.now - logged_at) > 0.5 or q.mode ~= logged_mode) then
              local lv = {}
              for i, zn in ipairs(gave) do lv[i] = level(zn) .. (zn.cc and " (stuns)" or "") end
              U.log("dodge: no way out of every area, %d given up (danger %s), try %d: %s", #gave,
                table.concat(lv, ", "), tries, on and "walk kept on, a new one reads as too late" or q.mode)
            end
            q.gave, q.at, q.t, p, t = gave, S.now, t2, q, t2
            return true
          end
        end
      end
      return false
    end
    local over, i = floors(math.huge), 1
    while not over and i <= #mine do
      local r, j = rank(mine[i]), i
      while mine[j + 1] and rank(mine[j + 1]) == r do j = j + 1 end -- mine[i..j]: one rank
      for k = i, j do -- each alone
        out[mine[k]] = true
        over = over or floors(r)
        out[mine[k]] = nil
      end
      for k = i, j do out[mine[k]] = true end
      if j > i then over = over or floors(r) end -- then all of them
      i = j + 1
    end
    zones = all
    if on then return end
  end
  -- Debug Mode: an escape spell planned and not yet pressed whose plan changes under it, as its aim
  -- starts again each time. A hook landed 0.09 s after Sanguine Retreat was planned, with no press
  -- at all (2026-11-17), where a press comes 0.00-0.04 s after the plan
  if ui.sp_debug:Get() and prev and prev.mode == "spell" and not prev.cast_at and not prev.spell.block then
    local sp = p.mode == "spell" and not p.spell.block and p.spell
    p.since, p.changes = prev.since or prev.at, (prev.changes or 0) + 1
    U.log("dodge: %s planned %.2f s ago and not pressed yet: %s (change %d)", prev.spell.name, S.now - p.since,
      sp and ("its spot moved %.1f m"):format(sqrt((sp.x - prev.spell.x) ^ 2 + (sp.y - prev.spell.y) ^ 2) / CFG.UNITS_PER_M)
      or ("now " .. p.mode), p.changes)
  end
  -- the dodge from its first plan on, for the "dodge over" line: carried from plan to plan
  p.run = prev and prev.run or { at = S.now, x = o.x, y = o.y, mode = p.mode, t = t, hp = hp, n = 0,
    plan = p.mode == "walk" and p.walk or p.mode == "dash" and p.dash.time or nil }
  p.run.n = p.run.n + 1
  S.dodge = p
  if ui.sp_debug:Get() and (abs(S.now - logged_at) > 0.5 or p.mode ~= logged_mode) then
    logged_at, logged_mode = S.now, p.mode
    local walk = p.walk and ("walking takes " .. secs(p.walk)) or ("no walkable safe spot within " .. REACH .. " cells")
    if wind > 0 then walk = walk .. (", each way out counting %.2f s to let go of your wind-up"):format(wind) end
    if slow > 0 then
      walk = walk .. (" (slowed %.0f%%)"):format(slow * 100)
    elseif EModifierState and U.try(S.me, "has_modifier_state", EModifierState.MODIFIER_STATE_SLOWED) == true then
      walk = walk .. " (slowed, amount unread)"
    end
    if crawl then walk = walk .. (" (your cast holds you to %.1f m/s)"):format(crawl / CFG.UNITS_PER_M) end
    if hold then walk = walk .. ", you are " .. hold end
    -- the turrets and enemy heroes near enough to weigh in, and whether the move ends clear of them
    local near = {}
    for _, hz in ipairs(hazards) do
      local d = sqrt((hz.x - o.x) ^ 2 + (hz.y - o.y) ^ 2)
      if d < hz.r + REACH * CELL then
        near[#near + 1] = ("%s %.1f m off (range %.0f)"):format(hz.kind, d / CFG.UNITS_PER_M, hz.r / CFG.UNITS_PER_M)
      end
    end
    local round = #near == 0 and "" or ("; %s, ends %s"):format(table.concat(near, ", "),
      p.goal and (p.goal.haz or 0) > 0 and "in one (nowhere clear of them)" or "clear of them")
    if toward and p.goal then
      round = ("; aggressive: ends %.1f m from the nearest enemy hero, %.1f m now"):format(
        sqrt((p.goal.x - toward.x) ^ 2 + (p.goal.y - toward.y) ^ 2) / CFG.UNITS_PER_M,
        sqrt((o.x - toward.x) ^ 2 + (o.y - toward.y) ^ 2) / CFG.UNITS_PER_M)
    end
    -- what spot_score weighed, each as the move ends against where you stand
    if home and p.goal then
      round = round .. ("; retreat: ends %.1f m back toward your base, counted x%.1f"):format(
        ((p.goal.x - o.x) * home.x + (p.goal.y - o.y) * home.y) / CFG.UNITS_PER_M, home_scale)
    end
    if #friends > 0 and p.goal then
      local function nearest(c)
        local d = math.huge
        for _, f in ipairs(friends) do d = math.min(d, sqrt((c.x - f.x) ^ 2 + (c.y - f.y) ^ 2)) end
        return d / CFG.UNITS_PER_M
      end
      round = round .. ("; team: ends %.1f m from the nearest ally hero or walker, %.1f m now"):format(
        nearest(p.goal), nearest(o))
    end
    if #eyes > 0 and p.goal then
      round = round .. ("; cover: of %d enemy hero%s looking, %d see where it ends, %d see you now"):format(
        #eyes, #eyes > 1 and "es" or "", seen(p.goal), seen(o))
    end
    if lean and p.goal then
      round = round .. ("; momentum: ends %.1f m on the way you were going"):format(
        ((p.goal.x - o.x) * lean.x + (p.goal.y - o.y) * lean.y) / CFG.UNITS_PER_M)
    end
    -- what it answers: the spells cast at you and those whose areas you stand in. Unnamed, a
    -- match's plans had to be matched to spells by the lines near them (2026-11-28)
    local vs, had = {}, {}
    for _, list in ipairs({ targets, zones }) do
      for _, zn in ipairs(list) do
        if zn.name and not had[zn.name] and (list == targets or inside(zn, o.x, o.y, o.z)) then
          had[zn.name], vs[#vs + 1] = true, zn.name
        end
      end
    end
    vs = #vs > 0 and "; against " .. table.concat(vs, ", ") or ""
    -- a walk's length against the straight line to its end: how far round walls and areas it goes
    if p.mode == "walk" and p.goal then
      round = round .. ("; %.1f m straight"):format(sqrt((p.goal.x - o.x) ^ 2 + (p.goal.y - o.y) ^ 2) / CFG.UNITS_PER_M)
    end
    round = round .. vs
    if p.mode == "walk" then
      U.log("dodge: walk %.1f m, %s, hits in %s%s", path_length(p.path) / CFG.UNITS_PER_M, walk, secs(t), round)
      if p.first and p.goal ~= p.first and p.goal.score then
        log_weights(p.goal, p.first, ("a way out costing %.1f m more than the nearest one"):format(
          (p.goal.g - p.first.g) * CELL / CFG.UNITS_PER_M))
      end
    elseif p.mode == "dash" then
      U.log("dodge: %s %.1f m, out in %s, hits in %s (%s)%s%s", p.dash.air and "air dash" or "dash",
        sqrt((p.dash.x - o.x) ^ 2 + (p.dash.y - o.y) ^ 2)
        / CFG.UNITS_PER_M, secs(p.dash.time), secs(t), walk,
        p.dash.late and ", late, but staying is sure to be caught as the parry ends" or "", round)
      if p.dash.over then
        log_weights(p.dash, p.dash.over, ("a dash out in %s over the soonest one out, in %s"):format(
          secs(p.dash.time), secs(p.dash.over.time)))
      end
    elseif p.mode == "spell" and p.spell.block then
      U.log("dodge: %s, timed to the hit, hits in %s (%s, %s)%s", p.spell.name, secs(t), walk, p.why, vs)
    elseif p.mode == "spell" then
      U.log("dodge: %s to a spot %.1f m off, flies in %s, hits in %s (%s, %s)%s", p.spell.name,
        sqrt((p.spell.x - o.x) ^ 2 + (p.spell.y - o.y) ^ 2) / CFG.UNITS_PER_M, secs(p.spell.cast),
        secs(t), walk, p.why, round)
      if p.spell.over then
        log_weights(p.spell, p.spell.over, p.spell.name .. " to a spot other than the one it takes with every weight at 0")
      end
    elseif p.mode == "counterspell" then
      U.log("dodge: counterspell, parry %s before the hit%s, hits in %s (%s, %s)%s", secs(p.lead or E.COUNTER_LEAD),
        p.path and ", walking away until then" or "", secs(t), walk, p.why, vs)
    else
      U.log("dodge: no escape, hits in %s: %s, %s%s", secs(t), walk, p.why, vs)
    end
  end
end

-- inside a guarded area that is still to hit someone at (x, y): a shot already past there doesn't count
function E.threatened(x, y, h)
  for _, zn in ipairs(zones) do
    if guard_on(zn) and inside(zn, x, y, h) and time_left(zn, { x = x, y = y }) ~= false then return true end
  end
  return false
end

-- whether a spell of DANGEROUS or over is cast at you or has you in its area now. Kept on its plan
-- once true (own_spells), as you walk out of the area. A heavy melee isn't a spell: never dangerous
function E.dire_now()
  for _, zn in ipairs(targets) do
    if level(zn) >= DANGEROUS then return true end
  end
  local o = S.me and U.try(S.me, "get_origin")
  for _, zn in ipairs(o and zones or {}) do
    if level(zn) >= DANGEROUS and inside(zn, o.x, o.y, o.z) then return true end
  end
  return false
end

E.pinned, E.camera_yaw, E.speed_stat, E.WALK_SPEED = pinned, camera_yaw, speed_stat, WALK_SPEED
E.parry_down, E.counter_down, E.ticked, E.secs = parry_down, counter_down, ticked, secs

-- The input side: as it loads it reads the fields above and adds E.steer and E.wind_up. It asks for
-- this module by name, so E is given out before it is loaded
package.loaded["spelldrawer_evade"] = E
require("spelldrawer_steer")

return E
