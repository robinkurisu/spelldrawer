-- The grid search for a safe spot: a uniform-cost search out from you over CELL-sized cells, each
-- with its floor traced (steps walked up, ledges and walls not), for the nearest cell out of every
-- area, and the path there.

local U = require("utils.all")

local S = U.state
local abs = math.abs
local sqrt = math.sqrt

local CELL = require("evade.common").CELL
local REACH = require("evade.common").REACH
local KNEE = require("evade.common").KNEE
local HULL = require("evade.common").HULL
local fraction = require("evade.common").fraction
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

local fmemo, cmemo, memo_at = nil, nil, nil -- this frame's traces: give_up searches the same cells again

-- walks `t` to its table at key `k`, making it as needed: the memos are nested numbers, where the
-- string keys they used to be keyed by cost six number->string conversions a trace
local function branch(t, k)
  local n = t[k]
  if not n then
    n = {}
    t[k] = n
  end

  return n
end

-- the floor under (x, y) within a step up or a drop down from height z; nil for a wall (the trace
-- starts in it or lands on top of it) or a ledge (nothing below). Each trace runs once a frame
local function floor_at(x, y, z)
  if memo_at ~= S.now then
    fmemo, cmemo, memo_at = {}, {}, S.now
  end

  local u = branch(branch(fmemo, x), y)
  local f = u[z]
  if f == nil then
    f = fraction(Vector(x, y, z + KNEE), Vector(x, y, z - DROP))
    if f ~= f then -- a NaN fraction would poison every key and height built from it
      f = 0
    end

    u[z] = f
  end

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
-- than the line. Memoized by the cells' coordinates: a frame's give-up searches re-run the same
-- steps over the same cells
local function clear(a, b)
  if memo_at ~= S.now then
    fmemo, cmemo, memo_at = {}, {}, S.now
  end

  local t = branch(branch(branch(cmemo, a.x), a.y), a.z)
  t = branch(branch(t, b.x), b.y)
  local f = t[b.z]
  if f == nil then
    local dx, dy = b.x - a.x, b.y - a.y
    local k = HULL / math.max(1, sqrt(dx * dx + dy * dy))
    f = fraction(Vector(a.x, a.y, a.z + KNEE), Vector(b.x + dx * k, b.y + dy * k, b.z + KNEE)) >= 1
    t[b.z] = f
  end

  return f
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

-- How far past the nearest way out the search goes on: DETOUR for one clear of hazards; a quarter
-- of that inside a turret whose range takes in all the search reaches (there is no cell out of it
-- to look for, only the least deep); AGGRO_DETOUR for Aggressive Dodge.
local function detour_for(o)
  if around.toward then
    return AGGRO_DETOUR
  end

  local corner = REACH * CELL * 1.415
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

-- the cell at grid (i, j): its floor is traced the first time a search of the frame reaches it
-- from height `from_z`; a later search of the frame (a give-up try) re-reads it against its own
-- areas, and re-resolves the floor only from a height it hasn't read it from (the memo makes that
-- free when heights repeat)
local function cell_at(s, i, j, from_z)
  local key = (i + REACH) * s.W + j + REACH
  local n = s.cells[key]
  if n then
    if n.try ~= s.try then -- the areas narrowed between tries: danger is all that reads them
      n.try, n.done, n.from, n.g, n.score = s.try, nil, nil, nil, nil
      if n.i ~= 0 or n.j ~= 0 then
        if n.z_from ~= from_z then
          local z = floor_at(n.x, n.y, from_z)
          n.z, n.blocked, n.z_from = z or from_z, not z, from_z
        end

        n.hot = not n.blocked and danger(n.x, n.y, n.z) or false
      else
        n.hot = true -- the spot you stand on: always hot, its height yours
      end
    end

    return n
  end

  local x, y = s.o.x + i * CELL, s.o.y + j * CELL
  local z = floor_at(x, y, from_z)
  n = { i = i, j = j, x = x, y = y, z = z or from_z, blocked = not z, z_from = from_z, try = s.try }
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
    if abs(i) <= REACH and abs(j) <= REACH then
      local n = cell_at(s, i, j, c.z)
      if not n.blocked and not n.done and n.z - c.z <= STEP_UP then
        push(s.heap, { g = step_cost(c, d, n), n = n, from = c })
      end
    end
  end
end

-- this frame's traced cells, shared by the frame's searches: a give-up try re-runs its steps over
-- them instead of tracing them again. `grid_o`: the spot they reach out from, which a frame's
-- searches share
local grid, grid_at, grid_o = nil, nil, nil
local try_n = 0 -- which search of the frame last read a cell

-- The search out from `o`: the first cell out of every area to come off the heap is the cheapest to
-- reach, so it is both the safe spot and the end of the path there. Returns a plan: every cell
-- looked at, the spot (`goal`) and the path to it, the nearest way out (`near`, hazards or not) and
-- the nearest clear of hazards (`first`). `keep_cells`: gather the cells into the plan, which only
-- the Dodge Debug drawing reads
local function search(o, keep_cells)
  local W = 2 * REACH + 1
  if grid_at ~= S.now or grid_o ~= o then
    grid, grid_at, grid_o, try_n = {}, S.now, o, 0
  end

  try_n = try_n + 1
  local s = { o = o, W = W, try = try_n, cells = grid, heap = {} }
  local start = s.cells[REACH * W + REACH]
  if not start then
    start = { i = 0, j = 0, x = o.x, y = o.y, z = o.z, haz = hazard(o.x, o.y) }
    s.cells[REACH * W + REACH] = start
  end

  start.try, start.hot, start.done, start.from, start.g, start.score = try_n, true, nil, nil, 0, nil
  s.heap[1] = { g = 0, n = start }
  local detour = detour_for(o)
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
  }
  if keep_cells then
    for _, c in pairs(s.cells) do
      if c.try == s.try then
        table.insert(plan.cells, c)
      end
    end
  end

  if goal then
    plan.path = path_to(goal)
  end

  return plan
end

return {
  floor_at = floor_at,
  path_to = path_to,
  search = search,
}
