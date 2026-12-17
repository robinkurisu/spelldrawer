-- The grid search for a safe spot: a uniform-cost search out from you over CELL-sized cells, each
-- with its floor traced (steps walked up, ledges and walls not), for the nearest cell out of every
-- area, and the path there.

local U = require("utils.all")

local S = U.state
local abs = math.abs
local sqrt = math.sqrt

local CELL = require("evade.common").CELL
local REACH = require("evade.common").REACH
local MAX_REACH = require("evade.common").MAX_REACH
local KNEE = require("evade.common").KNEE
local HULL = require("evade.common").HULL
local tuning = require("evade.common").tuning
local frame = require("evade.common").frame
local fraction = require("evade.common").fraction
local inside = require("evade.zones").inside
local danger = require("evade.zones").danger
local around = require("evade.hazards").around
local hazard = require("evade.hazards").hazard
local spot_score = require("evade.hazards").spot_score

local STEP_UP = 30 -- tallest step walked up; taller is a wall
local DROP = 120 -- deepest step walked down; deeper is a ledge the search won't take
local DANGER_COST = 5 -- a step into an area costs this many safe steps: the path leaves danger the quickest way
local HAZARD_COST = 3 -- a step at a hazard's middle costs this many more safe steps, less nearer its edge
local DETOUR = 16 -- cost (about cells) past the nearest way out the search goes on for one clear of hazards
local AGGRO_DETOUR = REACH -- the same for Aggressive Dodge, for the way out ending nearest `toward`
local CHOICE = 4 -- ways out clear of hazards up to this much further than the nearest are scored
local TURN = 0.02 -- a step turned back from `lean` costs this share more: only a tie-breaker
local DIRS = { -- the 8 steps from a cell
  { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 },
  { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 },
}

local memo, memo_at = {}, nil -- this frame's traces: give_up searches the same cells again

-- fraction from (ax, ay, az) to (bx, by, bz), each trace run once a frame
local function traced(ax, ay, az, bx, by, bz)
  if memo_at ~= S.now then
    memo, memo_at = {}, S.now
  end

  local k = ax .. " " .. ay .. " " .. az .. " " .. bx .. " " .. by .. " " .. bz
  local f = memo[k]
  if not f then
    f = fraction(Vector(ax, ay, az), Vector(bx, by, bz))
    memo[k] = f
  end

  return f
end

-- the floor under (x, y) within a step up or a drop down from height z; nil for a wall (the trace
-- starts in it or lands on top of it) or a ledge (nothing below)
local function floor_at(x, y, z)
  local f = traced(x, y, z + KNEE, x, y, z - DROP)
  if f >= 1 then
    return nil
  end

  local fz = z + KNEE - (KNEE + DROP) * f
  if fz > z + STEP_UP then
    return nil
  end

  return fz
end

-- nothing in the way between two cells, at knee height so steps aren't walls. The trace runs HULL
-- past `b`: a cell with a wall that near ahead is one you'd be walked into, your body being wider
-- than the line
local function clear(a, b)
  local dx, dy = b.x - a.x, b.y - a.y
  local k = HULL / math.max(1, sqrt(dx * dx + dy * dy))
  return traced(a.x, a.y, a.z + KNEE, b.x + dx * k, b.y + dy * k, b.z + KNEE) >= 1
end

-- pushes step `c` ({ g, n, from }: cell `n` reached from `from` at path cost `g`) on heap `h`,
-- cheapest on top
local function push(h, c)
  local i = #h + 1
  h[i] = c
  while i > 1 do
    local p = math.floor(i / 2)
    if h[p].g <= c.g then
      break
    end

    h[i], h[p], i = h[p], c, p
  end
end

-- the cheapest cell off heap `h`
local function pop(h)
  local top, last, n = h[1], h[#h], #h - 1
  h[#h] = nil
  if n == 0 then
    return top
  end

  local i = 1
  while true do
    local l = 2 * i
    if l > n then
      break
    end

    if l < n and h[l + 1].g < h[l].g then
      l = l + 1
    end

    if h[l].g >= last.g then
      break
    end

    h[i], i = h[l], l
  end

  h[i] = last
  return top
end

-- the path from the search's start to cell `c`
local function path_to(c)
  local path = {}
  while c do
    table.insert(path, 1, c)
    c = c.from
  end

  return path
end

-- How many cells each way to search from `o`: the base reach, or as far as you can walk before
-- `t` (less reaction), and at least out of a circle you stand in (a wide ring).
local function reach_for(o, t, speed)
  local reach = REACH
  if t and speed and t > 0 then
    reach = math.max(reach, math.ceil(math.max(0, t - tuning.react) * speed / CELL) + 2)
  end

  if o then
    for _, zn in ipairs(frame.zones) do
      if zn.kind == "circle" and inside(zn, o.x, o.y, o.z) then
        local out = zn.r + tuning.margin
          - sqrt((o.x - zn.x) ^ 2 + (o.y - zn.y) ^ 2)
        if out > 0 then
          reach = math.max(reach, math.ceil(out / CELL) + 2)
        end
      end
    end
  end

  return math.max(REACH, math.min(MAX_REACH, reach))
end

-- How far past the nearest way out the search goes on: DETOUR for one clear of hazards; a quarter
-- of that inside a turret whose range takes in all the search reaches (there is no cell out of it
-- to look for, only the least deep); AGGRO_DETOUR for Aggressive Dodge.
local function detour_for(o, reach)
  if around.toward then
    return AGGRO_DETOUR
  end

  local corner = reach * CELL * 1.415
  for _, hz in ipairs(around.hazards) do
    if hz.r > corner and (o.x - hz.x) ^ 2 + (o.y - hz.y) ^ 2 < (hz.r - corner) ^ 2 then
      return DETOUR / 4
    end
  end

  return DETOUR
end

-- A cell out of every area, taken off the heap: the nearest way out (`near`); of those clear of
-- hazards, the first (`first`) and the best scored up to CHOICE past it (`goal`), only where a walk
-- ends (the first cell out of the areas on its way); else the least deep in hazards, or for
-- Aggressive Dodge the nearest `toward` (`least`).
local function settle(s, c)
  s.near = s.near or c
  if c.haz == 0 and not around.toward then
    s.first = s.first or c
    if c == s.first or c.from.hot then
      local extra = (c.g - s.first.g) * CELL
      c.score = extra + spot_score(c, s.goal and s.goal.score - extra)
      if not s.goal or c.score < s.goal.score then
        s.goal = c
      end
    end

    return
  end

  local toward = around.toward
  c.score = toward and (c.x - toward.x) ^ 2 + (c.y - toward.y) ^ 2 or c.haz
  if not s.least or c.score < s.least.score then
    s.least = c
  end
end

-- the cell at grid (i, j), traced once when first reached from height `from_z`: its floor (none:
-- blocked), whether it is in an area, and how deep in the hazards
local function cell_at(s, i, j, from_z)
  local key = (i + s.reach) * s.W + j + s.reach
  local n = s.cells[key]
  if n then
    return n
  end

  local x, y = s.o.x + i * CELL, s.o.y + j * CELL
  local z = floor_at(x, y, from_z)
  n = { i = i, j = j, x = x, y = y, z = z or from_z, blocked = not z }
  n.hot = z ~= nil and danger(x, y, z)
  n.haz = hazard(x, y)
  s.cells[key] = n
  return n
end

-- the path cost to `n` through `c`, along `d`: a diagonal step is longer, a turn from `lean` a
-- little dearer, a step into an area DANGER_COST and into a hazard up to HAZARD_COST more
local function step_cost(c, d, n)
  local lean = around.lean
  local diag = d[1] ~= 0 and d[2] ~= 0
  local turn = 1
  if lean then
    local along = (d[1] * lean.x + d[2] * lean.y) / (diag and 1.414 or 1)
    turn = 1 + TURN * (1 - along) / 2
  end

  return c.g + (diag and 1.414 or 1) * turn * ((n.hot and DANGER_COST or 1) + HAZARD_COST * n.haz)
end

-- pushes the steps from `c` to its neighbours on a floor, no taller a step up than STEP_UP; what is
-- in the way is traced when a step comes off the heap, not here
local function expand(s, c)
  for _, d in ipairs(DIRS) do
    local i, j = c.i + d[1], c.j + d[2]
    if abs(i) <= s.reach and abs(j) <= s.reach then
      local n = cell_at(s, i, j, c.z)
      if not n.blocked and not n.done and n.z - c.z <= STEP_UP then
        push(s.heap, { g = step_cost(c, d, n), n = n, from = c })
      end
    end
  end
end

-- The search out from `o` (`reach`: cells each way, base REACH when nil): the first cell out of
-- every area to come off the heap is the cheapest to reach, so it is both the safe spot and the
-- end of the path there. Returns a plan: every cell looked at, the spot (`goal`) and the path to
-- it, the nearest way out (`near`, hazards or not) and the nearest clear of hazards (`first`).
local function search(o, reach_arg)
  local reach = math.floor(math.max(REACH, math.min(MAX_REACH,
    tonumber(reach_arg) or REACH)) + 0.5)
  local W = 2 * reach + 1
  local haz = hazard(o.x, o.y)
  local start = { i = 0, j = 0, x = o.x, y = o.y, z = o.z, g = 0, hot = true, haz = haz }
  local s = { o = o, W = W, reach = reach, cells = { [reach * W + reach] = start },
    heap = { { g = 0, n = start } } }
  local detour = detour_for(o, reach)
  while #s.heap > 0 do
    local e = pop(s.heap)
    if s.near and e.g > s.near.g + detour or s.first and e.g > s.first.g + CHOICE then
      break
    end

    -- the wall trace only for the cheapest step to a cell, and the next if that one is walled
    local c = e.n
    if not c.done and (not e.from or clear(e.from, c)) then
      c.done, c.g, c.from = true, e.g, e.from
      if not c.hot then
        settle(s, c)
      end

      expand(s, c)
    end
  end

  local goal = s.goal or s.least
  local plan = {
    cells = {},
    goal = goal,
    k = 2,
    at = S.now,
    from = start,
    near = s.near,
    first = s.first,
    reach = reach,
  }
  for _, c in pairs(s.cells) do
    table.insert(plan.cells, c)
  end

  if goal then
    plan.path = path_to(goal)
  end

  return plan
end

return {
  floor_at = floor_at,
  path_to = path_to,
  reach_for = reach_for,
  search = search,
}
