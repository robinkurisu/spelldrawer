-- When the debuffs on a hero call for a dispel: a level 3 debuff at once; below that, NEED points
-- (two level 2s, a 2 and two 1s, four 1s), NEED_LOW at low health.

local DEBUFFS = require("dispel.debuffs").DEBUFFS
local GLOBAL = require("dispel.debuffs").GLOBAL

local NEED = 4 -- points of level 1 and 2 debuffs a dispel waits for
local NEED_LOW = 2 -- the same at low health

local rows = {} -- modifier name -> its row, or false for none: worked out once per name

-- the row of `key`'s debuff named `rest` (the modifier path under the ability), or nil
local function ability_row(key, rest)
  for _, r in ipairs(DEBUFFS[key] or {}) do
    if rest == r[1] or rest:sub(-#r[1] - 1) == "/" .. r[1] then
      return { r[1], r[2], r[3], key = key }
    end
  end

  return nil
end

-- the row of a modifier named `name` (as the game names it on you), with the ability it is under
-- (`key`); nil when it is no debuff this knows
local function find(name)
  local row = rows[name]
  if row ~= nil then
    return row or nil
  end

  local low = name:lower()
  row = GLOBAL[low]
  local key, rest = low:match("^([^/]+)/(.+)$")
  if key then
    row = ability_row(key, rest) or row
  end

  rows[name] = row or false
  return row
end

-- Whether a stacking debuff is at its max: `n` its stacks, `max` its own max (both as read, or
-- nil), `known` the table's (a number, or true for none known). Unreadable counts as not there yet.
local function maxed(n, max, known)
  local need = max and max > 1 and max or type(known) == "number" and known or nil
  return n ~= nil and need ~= nil and n >= need
end

-- the points of `levels` (a level 2 or 3 is 2 points, a level 1 one) and the worst level among them
local function tally(levels)
  local points, top = 0, 0
  for _, l in ipairs(levels) do
    top = math.max(top, l)
    points = points + (l >= 2 and 2 or 1)
  end

  return points, top
end

-- whether to dispel `levels` (the level of each debuff on a hero): true, why and whether a level 3
-- calls for it (a quicker reaction), or false
local function decide(levels, low_health)
  local points, top = tally(levels)
  if top >= 3 then
    return true, "a level 3 debuff", true
  end

  local need = low_health and NEED_LOW or NEED
  if points >= need then
    return true, ("%d points of %d"):format(points, need)
  end

  return false
end

-- how dangerous a hero's debuffs (their `levels`) are, to pick between allies: the worst level
-- first, then their points
local function score(levels)
  local points, top = tally(levels)
  return top * 100 + points
end

return {
  find = find,
  maxed = maxed,
  decide = decide,
  score = score,
}
