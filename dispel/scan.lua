-- Reads who needs a dispel, every SCAN_EVERY: the debuffs on you and their verdict; and, with an
-- item ready that can be cast on someone else (Divine Barrier), your allies in reach and sight.
-- Sets the two tracks, ME and ALLY, each with its own wait, for press.lua.

local U = require("utils.all")
local ui, debugging = require("menu.controls").ui, require("menu.controls").debugging

local CFG = U.CFG
local S = U.state
local abs = math.abs

local find = require("dispel.rules").find
local maxed = require("dispel.rules").maxed
local decide = require("dispel.rules").decide
local score_of = require("dispel.rules").score

local SCAN_EVERY = 0.1 -- seconds between reads of the debuffs
local PRESS_EVERY = 0.5 -- seconds before it is pressed again, if the press didn't take
local MIN_LEFT = 0.25 -- a debuff with less than this left isn't worth it
local LOW_HEALTH = 0.5 -- at or under this share of health, NEED_LOW points call for it (the dodge's is 50%)
-- the allies Divine Barrier can be cast on are within its Cast Range 40 m (5% short of it)
-- shortcut: the range Greater Expansion adds isn't used
local ALLY_RANGE = 40 * 0.95 * CFG.UNITS_PER_M

-- The two dispels that can be under way at once, each with its own wait: yours and an ally's, when
-- one item is ready for you and another for him (Dispel Magic and Divine Barrier). Of each:
--   go          the debuffs call for it, as of the last read; why: those debuffs, for the log
--   since       S.now they first did; last: S.now they last did; react: this dispel's wait
--   by          S.now a level 3 debuff is about to run out: pressed by then, the wait up or not
--   low         the last read had the hero at low health; ent, h: ALLY's hero and his handle
--   urgent      a level 3 debuff calls for it: the quicker reaction time
--   pressed_at  S.now it was last pressed
local ME = { go = false, pressed_at = -math.huge }
local ALLY = { go = false, pressed_at = -math.huge }
local told = { what = nil, at = nil } -- what Debug Mode last said of a dispel held back, and when

local stack_logged = {} -- Debug Mode: debuff name -> the stacks last said
local held_logged = nil -- Debug Mode: your debuffs last said to be not enough yet
local ally_item_logged = nil -- Debug Mode: whether an item for allies was last said to be ready
local allies_logged = nil -- Debug Mode: the ally counts last said
local ally_logged = {} -- Debug Mode: ally handle -> his debuffs last said

-- the row of a debuff named `name` on `ent`, if it is one and not counted yet (`seen`). A hero's
-- own modifier of that name isn't a debuff (Haze's own Fixation watcher)
local function debuff_row(ent, name, seen)
  local row = name and not seen[name] and find(name)
  if row and row.key and row.key:sub(1, 8) ~= "upgrade_" and U.find_ability(ent, row.key) then
    return nil
  end

  return row
end

-- Whether debuff `m` (named `name`, row `row`, `left` seconds left: 0 is no end, or unread) counts
-- now: not about to end, and a stacking one only at its max. Notes the stacks for Debug Mode (yours
-- only: allies' would flood it).
local function counts(ent, m, name, row, left, stacks)
  if left ~= 0 and left < MIN_LEFT then
    return false
  end

  if not row[3] then
    return true
  end

  local n, max = tonumber(U.field(m, "m_iStackCount")), tonumber(U.field(m, "m_iMaxStackCount"))
  if ent == S.me and debugging() then
    local s = stacks[name] or { 0 }
    s[1], s[2] = math.max(s[1], n or 0), max and max > 1 and max or row[3]
    stacks[name] = s
  end

  return maxed(n, max, row[3])
end

-- Debug Mode: each stacking debuff's stacks, the most of its name, once it changes (two of one name
-- each said the other's count every read)
local function log_stacks(stacks)
  for name, s in pairs(stacks) do
    if stack_logged[name] ~= s[1] then
      stack_logged[name] = s[1]
      U.log("dispel: %s at %.0f of %s stacks", name, s[1], tostring(s[2]))
    end
  end
end

-- the debuffs on `ent` (you, or an ally) now: their levels, their names for the log, and the least
-- time a level 3 has left
local function read(ent)
  local levels, names, seen, short = {}, {}, {}, nil
  local stacks = {}
  local mods = U.try(ent, "get_modifiers")
  for _, m in ipairs(type(mods) == "table" and mods or {}) do
    local name = U.try(m, "get_name")
    local row = debuff_row(ent, name, seen)
    local left = row and (tonumber(U.try(m, "get_remaining_duration")) or 0)
    if row and counts(ent, m, name, row, left, stacks) then
      seen[name] = true
      if row[2] >= 3 and left > 0 and (not short or left < short) then
        short = left
      end

      table.insert(levels, row[2])
      table.insert(names, ("%s (%d, %.1f s left)"):format(name, row[2], left))
    end
  end

  log_stacks(stacks)
  return levels, names, short
end

-- `ent`'s health as a share, 0 to 1, or nil (a reading over 1 is taken as a percent, as the dodge
-- does)
local function health(ent)
  local ok, hp = pcall(HERO_LIB.get_health_percent, ent)
  hp = ok and tonumber(hp) or nil
  if hp and hp > 1 then
    hp = hp / 100
  end

  return hp
end

-- The first of U.DISPEL_ITEMS you own, with its picture on in the Debuff Removal row (one that
-- doesn't read counts as on), that is ready: the item and its row. With `for_ally`, only one that
-- can be cast on someone else (`self` rows); never the row `skip`. With none ready, nil and the
-- name of the first you own, or nil with none owned.
local function pick(for_ally, skip)
  local owned
  for _, it in ipairs(U.DISPEL_ITEMS) do
    local on = U.try(ui.sp_dispel, "Get", it.name) ~= false
    local item = it ~= skip and (it.self or not for_ally) and on and U.find_ability(S.me, it.key)
    if item then
      owned = owned or it.name
      local ok, ready = pcall(HERO_LIB.is_ability_ready, item)
      if ok and ready == true then
        return item, it
      end
    end
  end

  return nil, owned
end

-- no wall between your eyes and an ally's chest (not U.in_sight, which is for enemies: allies read
-- "not in sight" with it)
local function clear_to(ent)
  local a, b = U.try(S.me, "get_origin"), U.try(ent, "get_origin")
  if not (a and b) then
    return false
  end

  local eyes = Vector(a.x, a.y, a.z + CFG.HEAD)
  local chest = Vector(b.x, b.y, b.z + CFG.BODY_Z)
  local tr = U.trace_line(eyes, chest, nil, true)
  local f = tr and U.field(tr, "fraction")
  return type(f) ~= "number" or f >= 0.99
end

-- How far hero unit `u` gets through the tests for Divine Barrier: 0 not another hero, 1 another
-- hero, 2 on your team, 3 within ALLY_RANGE, 4 in the Dodge Arc of where your camera faces (360:
-- all round; it is aimed silently), 5 in your sight too.
local function ally_stage(u, me_h, fov)
  if u.kind ~= "hero" or u.h == me_h then
    return 0
  end

  if not u.mine then
    return 1
  end

  local d = U.dist_to_me(U.try(u.e, "get_origin"))
  if not (d and d <= ALLY_RANGE) then
    return 2
  end

  if fov and fov < 360 and not U.in_view(u.e, fov) then
    return 3
  end

  if not clear_to(u.e) then
    return 4
  end

  return 5
end

-- the allies Divine Barrier can be cast on (in Debug Mode, how many pass each test, said when it
-- changes)
local function allies()
  local out, me_h = {}, U.handle(S.me)
  local fov = ui.sp_fov and ui.sp_fov:Get()
  local passed = { 0, 0, 0, 0 } -- other heroes, on your team, in range, in the arc
  for _, u in ipairs(U.units()) do
    local stage = ally_stage(u, me_h, fov)
    for k = 1, math.min(stage, 4) do
      passed[k] = passed[k] + 1
    end

    if stage == 5 then
      table.insert(out, u.e)
    end
  end

  local heroes = ("%d other heroes, %d on your team, "):format(passed[1], passed[2])
  local near = ("%d within 38 m, %d in the Dodge Arc, %d in sight"):format(
    passed[3], passed[4], #out)
  local said = heroes .. near
  if debugging() and said ~= allies_logged then
    U.log("dispel: allies: %s", said)
  end

  allies_logged = said
  return out
end

-- the last read's verdict for track `t`: `best` { ent, why, short, low }, or nil for none
local function set(t, best)
  if not best then
    t.go = false
    return
  end

  local h = best.ent and U.handle(best.ent) or nil
  if h ~= t.h then
    t.since, t.last = nil, nil -- another hero: his own wait
  end

  t.go, t.why, t.ent, t.h, t.low, t.urgent = true, best.why, best.ent, h, best.low, best.urgent
  -- a read before it would stop counting
  t.by = best.short and S.now + best.short - MIN_LEFT - SCAN_EVERY or nil
end

-- Your own dispel: the debuffs on you, unless it was just pressed (its purge may not show yet).
-- Returns the verdict for ME, or nil; `item` and `it` are the item ready for you, if any.
local function scan_me(item, it)
  local levels, names, short = read(S.me)
  -- abs: curtime restarts on each map
  if #levels == 0 or abs(S.now - ME.pressed_at) < PRESS_EVERY then
    return nil
  end

  local hp = health(S.me)
  local low = hp ~= nil and hp <= LOW_HEALTH
  local ok, why, urgent = decide(levels, low)
  local on = table.concat(names, ", ")
  local same = on:gsub(", [%d.]+ s left", "") -- without the times: said once, not every read
  if not ok and debugging() and same ~= held_logged then
    U.log("dispel: held, not enough yet: %s", on)
  end

  held_logged = same
  if ok and item then
    return { why = why .. ": " .. on, short = short, low = low, urgent = urgent }
  end

  -- once a second, whatever is on you: an aura's debuff coming and going makes each read a new list
  local told_lately = told.what == "cd" .. same or abs(S.now - (told.at or -math.huge)) <= 1
  if ok and debugging() and not told_lately then
    U.log("dispel: wanted, but %s isn't ready, %s: %s", it, why, on)
    told.what, told.at = "cd" .. same, S.now
  end

  return nil
end

-- Debug Mode: an ally's debuffs, said when they change
local function log_ally(a, names)
  local h = U.handle(a) or 0
  local on = table.concat(names, ", "):gsub(", [%d.]+ s left", "")
  if ally_logged[h] ~= on then
    ally_logged[h] = on
    U.log("dispel: ally %s has %s", tostring(h), on ~= "" and on or "no debuffs it knows")
  end
end

-- weighs ally `a` against `best` so far: the most dangerous debuffs first (score), of two alike the
-- one lower on health; only one whose debuffs call for a dispel
local function weigh_ally(a, best)
  local levels, names, short = read(a)
  if debugging() then
    log_ally(a, names)
  end

  local score = #levels > 0 and score_of(levels)
  local hp = score and (health(a) or 1)
  if not score or best and (score < best.score or score == best.score and hp >= best.hp) then
    return best
  end

  local low = hp <= LOW_HEALTH
  local ok, why, urgent = decide(levels, low)
  if not ok then
    return best
  end

  local pct = math.floor(hp * 100 + 0.5)
  return {
    ent = a,
    score = score,
    hp = hp,
    short = short,
    low = low,
    urgent = urgent,
    why = ("%s, on an ally at %d%% health: %s"):format(why, pct, table.concat(names, ", ")),
  }
end

-- Your allies' dispel, by the same levels, only with an item ready that can be cast on them (theirs
-- aren't read otherwise). You come first: the item your own debuffs call for (`mine`, `it`) is kept
-- for you, so an ally is looked at only with another ready for him. Returns the verdict for ALLY.
local function scan_allies(mine, it)
  local for_ally = pick(true, mine and it or nil)
  if debugging() and (for_ally ~= nil) ~= ally_item_logged then
    ally_item_logged = for_ally ~= nil
    U.log("dispel: an item to cast on allies is %s",
      for_ally and "ready: reading their debuffs" or "not ready: allies not read")
  end

  local best
  for _, a in ipairs(for_ally and allies() or {}) do
    best = weigh_ally(a, best)
  end

  return best
end

-- reads you, and your allies with an item ready for them, and sets ME and ALLY
local function scan()
  ME.go, ALLY.go = false, false
  local item, it = pick()
  if not (item or it) then
    return -- none owned
  end

  local mine = scan_me(item, it)
  local best = scan_allies(mine, it)
  set(ME, mine)
  set(ALLY, best)
end

return {
  SCAN_EVERY = SCAN_EVERY,
  PRESS_EVERY = PRESS_EVERY,
  ME = ME,
  ALLY = ALLY,
  told = told,
  read = read,
  pick = pick,
  scan = scan,
}
