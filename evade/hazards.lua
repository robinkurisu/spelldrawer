-- What a dodge weighs besides the spells: hazards to keep out of (enemy turrets ticked in Avoid
-- Turrets, enemy heroes), and how good a spot is to end on, by the Evade Weights sliders. These
-- only choose between ways out of a spell: one still ends in a hazard when no other way gets out,
-- as a spell's hit is sure and a turret's isn't.
--
-- The weights, each in units and only a tie-breaker (never worth a whole step through a spell):
--   Retreat: units gained along `home`, the way back: toward your nearest guardian or walker behind
--     you, else your Patron (with none to read, away from the enemy heroes in sight). Counts double
--     at low health, and half as much again for each enemy hero within FIGHT you are outnumbered by
--   Team: units nearer an ally hero (no nearer than TEAM_KEEP) or your walker, from `far` off it
--   Cover: COVER for each enemy hero within SIGHT who sees the spot
--   Momentum: units gained along `lean`, the way you were going

local U = require("utils.all")
local ui, debugging = require("menu.controls").ui, require("menu.controls").debugging

local CFG = U.CFG
local S = U.state
local abs = math.abs
local sqrt = math.sqrt

local frame = require("evade.common").frame
local ticked = require("evade.common").ticked
local tuned = require("evade.common").tuned
local fraction = require("evade.common").fraction

local TEAM_KEEP = 5 * CFG.UNITS_PER_M -- no nearer an ally hero than this: one blast doesn't take you both
local TEAM_FAR = 20 * CFG.UNITS_PER_M -- an ally hero further than this adds nothing
local FIGHT = 25 * CFG.UNITS_PER_M -- heroes within this count for being outnumbered
local COVER = 6 * CFG.UNITS_PER_M -- units a spot costs for each enemy hero who sees it
local SIGHT = 50 * CFG.UNITS_PER_M -- enemy heroes within this are looked at for Cover
local MOVING = CFG.UNITS_PER_M -- u/s: slower than this you aren't going anywhere
local POST_NEAR = 8 * CFG.UNITS_PER_M -- a guardian or walker of yours this near is where you are, not the way back
local TURRET_KEEP = 0.75 -- share of an enemy turret's range kept out of. shortcut: not measured
local TURRET_ITEM = { guardian = "Guardians", walker = "Walkers", patron = "Patron" } -- Avoid Turrets' items
-- each turret's attack range, m (deadlock.wiki)
-- shortcut: the Patron's isn't listed; taken as a guardian's until one is measured
local TURRET_RANGE = { guardian = 34, walker = 24, patron = 34 }

local around = { -- what a search weighs besides the spells, as of the last pick_hazards:
  hazards = {}, -- { x, y, r, kind }: enemy turrets and heroes, as circles on the flat
  toward = nil, -- Aggressive Dodge: the enemy hero at your crosshair, a dodge angled at him
  lean = nil, -- the way you are going, for ties (your run, else the last plan's spot)
  home = nil, -- the way back, a unit vector (Retreat)
  friends = {}, -- { x, y, keep, far }: ally heroes and your walkers (Team)
  eyes = {}, -- the heads of enemy heroes within SIGHT (Cover)
  weight = { retreat = 1, team = 1, cover = 1, momentum = 1 }, -- the Evade Weights sliders, doubled
  home_scale = 1, -- what Retreat counts times: for Debug Mode
}

-- how deep (x, y) is in the hazards: 0 out of them all, up to 1 at one's middle
local function hazard(x, y)
  local depth = 0
  for _, hz in ipairs(around.hazards) do
    local d2 = (x - hz.x) ^ 2 + (y - hz.y) ^ 2
    if d2 < hz.r * hz.r then
      depth = math.max(depth, 1 - sqrt(d2) / hz.r)
    end
  end

  return depth
end

-- this frame's sight results, by exact spot: the same candidate is scored several times in a plan
local seen_memo, seen_at = {}, nil

-- how many enemy heroes see a hero standing on cell `c`: walls only, a failed trace counts as
-- hidden
local function seen(c)
  if seen_at ~= S.now then
    seen_memo, seen_at = {}, S.now
  end

  local key = c.x .. " " .. c.y .. " " .. c.z
  local n = seen_memo[key]
  if n then
    return n
  end

  local chest, count = Vector(c.x, c.y, c.z + CFG.BODY_Z), 0
  for _, eye in ipairs(around.eyes) do
    if fraction(eye, chest, true) >= 1 then
      count = count + 1
    end
  end

  seen_memo[key] = count
  return count
end

-- How good `c` is to end a dodge on: the four weights in units, lower the better. Sight is traced
-- only for a spot that would beat `best` with no enemy seeing it. With `parts` (Debug Mode), what
-- each weight put in is left in it by name.
local function spot_score(c, best, parts)
  local p, pull = parts or {}, 0
  local w = around.weight
  p.retreat = around.home and -w.retreat * (c.x * around.home.x + c.y * around.home.y) or 0
  for _, f in ipairs(around.friends) do
    pull = math.max(pull, f.far - math.max(f.keep, sqrt((c.x - f.x) ^ 2 + (c.y - f.y) ^ 2)))
  end

  p.team = -w.team * pull
  p.momentum = around.lean and -w.momentum * (c.x * around.lean.x + c.y * around.lean.y) or 0
  local s = p.retreat + p.team + p.momentum
  if w.cover == 0 or not parts and best and s >= best then
    p.cover = 0
    return s
  end

  p.cover = w.cover * COVER * seen(c)
  return s + p.cover
end

-- Debug Mode: the weights at work, written only when they took a dodge somewhere other than `other`
-- (a walk's nearest way out, the dash out soonest, an escape spell's spot with every weight at 0):
-- what each weight put in for the spot taken over that one, and the sliders as set
local function log_weights(took, other, what)
  local a, b, m, says, sliders = {}, {}, CFG.UNITS_PER_M, {}, {}
  local sum = spot_score(other, nil, b) - spot_score(took, nil, a)
  for _, k in ipairs({ "retreat", "team", "cover", "momentum" }) do
    table.insert(says, ("%s %+.1f"):format(k, (b[k] - a[k]) / m))
    table.insert(sliders, ("%s %.2f"):format(k,
      around.weight[k] / 2 / (k == "retreat" and around.home_scale or 1)))
  end

  -- a dash the weights score even with the soonest is the one ending nearest the walk's way out
  U.log("dodge weights: took %s, the two %.1f m apart. In its favour, m: %s%s. Sliders: %s; " ..
    "retreat counted x%.1f",
    what, sqrt((took.x - other.x) ^ 2 + (took.y - other.y) ^ 2) / m, table.concat(says, ", "),
    abs(sum) < 0.05 * m and " (even: taken as the one nearest the walk's way out)" or "",
    table.concat(sliders, ", "), around.home_scale)
end

-- (x, y) as a unit vector, or 0, 0 when it is under a unit long
local function unit(x, y)
  local len = sqrt(x * x + y * y)
  if len < 1 then
    return 0, 0
  end

  return x / len, y / len
end

-- whether Aggressive Dodge's key is held
local function aggressive()
  local ctl = ui.sp_aggro
  if not ctl then
    return false
  end

  local ok, down = pcall(ctl.IsDown, ctl)
  return ok and down == true
end

-- the way you are going, for ties: your run, else toward the spot the last plan `prev` went for
local function pick_lean(o, prev)
  local motion = frame.motion
  local hx, hy = 0, 0
  if motion and motion.x * motion.x + motion.y * motion.y > MOVING * MOVING then
    hx, hy = motion.x, motion.y
  elseif prev and prev.goal then
    hx, hy = prev.goal.x - o.x, prev.goal.y - o.y
  end

  local len = sqrt(hx * hx + hy * hy)
  around.lean = not around.toward and len > 1 and { x = hx / len, y = hy / len } or nil
end

-- Aggressive Dodge: no hazards, and the dodge angled at the enemy hero nearest your crosshair
-- (`toward`), else the nearest enemy hero
local function aim_aggressive(o, me)
  local ok, aimed = pcall(function() return utils.find_nearest_fov_enemy() end)
  around.toward = ok and U.try(aimed, "get_origin") or nil
  if around.toward then
    return
  end

  local best
  for _, u in ipairs(U.units(debugging())) do
    local q = u.kind == "hero" and not u.mine and u.h ~= me and U.try(u.e, "get_origin")
    local d = q and (q.x - o.x) ^ 2 + (q.y - o.y) ^ 2
    if d and (not best or d < best) then
      best, around.toward = d, q
    end
  end
end

-- an enemy unit at `q`: a hazard round it (a hero, or a turret ticked in Avoid Turrets), and a
-- hero within SIGHT is one whose eyes count for Cover; returns whether it is such a hero
local function note_enemy(u, q, o, item)
  local r = u.kind == "hero" and CFG.HERO_KEEP * CFG.UNITS_PER_M
    or ticked("sp_turrets", item) and TURRET_RANGE[u.kind] * TURRET_KEEP * CFG.UNITS_PER_M
  if r and r > 0 then
    table.insert(around.hazards, { x = q.x, y = q.y, r = r, kind = u.kind })
  end

  if u.kind == "hero" and (q.x - o.x) ^ 2 + (q.y - o.y) ^ 2 < SIGHT * SIGHT then
    table.insert(around.eyes, Vector(q.x, q.y, q.z + CFG.HEAD))
    return true
  end

  return false
end

-- a unit of yours at `q`: your Patron (returned as `base`), an ally hero or walker to stay near, or
-- a guardian or walker on the way back (`posts`)
local function note_friend(u, q, posts)
  if u.kind == "patron" then
    return q
  end

  if u.kind == "hero" then
    table.insert(around.friends, { x = q.x, y = q.y, keep = TEAM_KEEP, far = TEAM_FAR })
    return nil
  end

  table.insert(posts, q)
  if u.kind == "walker" then
    table.insert(around.friends, { x = q.x, y = q.y, keep = 0,
      far = TURRET_RANGE.walker * CFG.UNITS_PER_M })
  end

  return nil
end

-- the squared distance from `a` to `b` on the map
local function d2(a, b)
  return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2
end

-- The way back: toward the nearest of your guardians and walkers behind you (nearer your Patron
-- than you are; any, if it doesn't read) and not within POST_NEAR (you are at that one), else your
-- Patron. Only with none of them to read is it away from the middle of the enemy heroes in sight.
local function home_way(o, base, posts, sx, sy)
  local back = base
  for _, q in ipairs(posts) do
    if d2(q, o) > POST_NEAR * POST_NEAR and (not base or d2(q, base) < d2(o, base))
      and (not back or d2(q, o) < d2(back, o)) then
      back = q
    end
  end

  local hx, hy = 0, 0
  if back then
    hx, hy = unit(back.x - o.x, back.y - o.y)
  elseif #around.eyes > 0 then
    hx, hy = unit(o.x - sx / #around.eyes, o.y - sy / #around.eyes)
  end

  if hx ~= 0 or hy ~= 0 then
    around.home = { x = hx, y = hy }
  end
end

-- The hazards as they stand round you at `o`, and what spot_score weighs; asked before each search.
local function pick_hazards(o)
  seen_memo, seen_at = {}, S.now
  local def = CFG.DEFAULTS
  around.hazards, around.toward, around.home, around.friends, around.eyes = {}, nil, nil, {}, {}
  -- twice the slider: at 0.5 a unit of Retreat or Team is worth a unit of a longer way out
  for _, k in ipairs({ "retreat", "team", "cover", "momentum" }) do
    around.weight[k] = 2 * tuned("sp_" .. k, def["sp_" .. k])
  end

  local me = U.handle(S.me)
  if aggressive() then
    aim_aggressive(o, me)
    return
  end

  local sx, sy, base = 0, 0, nil -- the enemy heroes in sight, summed, and your Patron
  local posts = {} -- your guardians and walkers
  local outnumbered = -1 -- enemy heroes within FIGHT, less your side's there: you and each ally hero
  for _, u in ipairs(U.units(debugging())) do
    local item = TURRET_ITEM[u.kind]
    local q = u.h ~= me and (u.kind == "hero" or item) and U.try(u.e, "get_origin")
    if q and u.kind == "hero" and (q.x - o.x) ^ 2 + (q.y - o.y) ^ 2 < FIGHT * FIGHT then
      outnumbered = outnumbered + (u.mine and -1 or 1)
    end

    if q and u.mine then
      base = note_friend(u, q, posts) or base
    elseif q and note_enemy(u, q, o, item) then
      sx, sy = sx + q.x, sy + q.y
    end
  end

  home_way(o, base, posts, sx, sy)
  local crowd = 0.5 * math.max(0, outnumbered)
  around.home_scale = math.min(3, 1 + (frame.low_health and 1 or 0) + crowd)
  around.weight.retreat = around.weight.retreat * around.home_scale
end

return {
  around = around,
  hazard = hazard,
  seen = seen,
  spot_score = spot_score,
  log_weights = log_weights,
  pick_lean = pick_lean,
  pick_hazards = pick_hazards,
}
