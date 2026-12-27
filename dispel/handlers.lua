-- Dispel Magic (upgrade_reduce_debuff_duration): "Purge all non-ultimate negative effects currently
-- applied to you. Cannot be used while Stunned or Slept." And Divine Barrier, cast on yourself when
-- Dispel Magic isn't there or ready, or on an ally (U.DISPEL_ITEMS). Pressed by itself, by what the
-- debuffs on you, or on him, add up to.
--
-- dispel/
--   handlers.lua  this file: rules, scanning, and pressing (steer)
--   debuffs.lua   the debuffs it removes and their levels: the file to edit when a hero changes

local U = require("utils.all")
local menu = require("menu.controls")
local debuffs = require("dispel.debuffs")

local CFG, S, abs = U.CFG, U.state, math.abs
local ui, debugging = menu.ui, menu.debugging
local DEBUFFS, GLOBAL = debuffs.DEBUFFS, debuffs.GLOBAL

local NEED, NEED_LOW = 4, 2 -- points of level 1 and 2 debuffs a dispel waits for (and at low health)
local SCAN_EVERY = 0.1 -- seconds between reads of the debuffs
local PRESS_EVERY = 0.5 -- seconds before it is pressed again, if the press didn't take
local MIN_LEFT = 0.25 -- a debuff with less than this left isn't worth it
-- fallback ally cast reach for Divine Barrier (40 m base, 5% short) when live scaled range isn't available
local ALLY_RANGE = 40 * 0.95 * CFG.UNITS_PER_M
-- seconds the debuffs may stop calling for it without the wait starting over (Grasping Hands)
local GRACE = 0.5
-- reaction wait picked anew per dispel (quicker for a level 3 debuff)
local REACT_MIN, REACT_MAX = 0.25, 0.8
local URGENT_MIN, URGENT_MAX = 0.1, 0.3
local CONFIRM = 0.4 -- seconds a cast at an ally is confirmed with clicks, at most
local CLICK_FOR = 0.15 -- seconds of clicks after the press: the cast is taken by then

-- The two dispels that can be under way at once, each with its own wait: yours and an ally's, when
-- one item is ready for you and another for him (Dispel Magic and Divine Barrier).
local ME = { go = false, pressed_at = -math.huge }
local ALLY = { go = false, pressed_at = -math.huge }
local told_what, told_at = nil, nil -- what Debug Mode last said of a dispel held back, and when

local rows = {} -- modifier name -> its row, or false for none: worked out once per name
local stack_logged = {} -- Debug Mode: debuff name -> the stacks last said
local held_logged = nil -- Debug Mode: your debuffs last said to be not enough yet
local ally_item_logged = nil -- Debug Mode: whether an item for allies was last said to be ready
local allies_logged = nil -- Debug Mode: the ally counts last said
local ally_logged = {} -- Debug Mode: ally handle -> his debuffs last said
local confirm = nil -- { ally, key, name, buff, at, n, had, taken }: cast at an ally being confirmed
local scanned_at = -math.huge -- when the debuffs were last read

-- the row of a modifier named `name` (as the game names it on you), with the ability it is under
-- (`key`); nil when it is no debuff this knows
local function find(name)
  local row = rows[name]
  if row ~= nil then return row or nil end

  local low = name:lower()
  local key, rest = low:match("^([^/]+)/(.+)$")
  local list = key and DEBUFFS[key]
  if list then
    for _, r in ipairs(list) do
      if rest == r[1] or rest:sub(-#r[1] - 1) == "/" .. r[1] then
        row = { r[1], r[2], r[3], key = key }
        break
      end
    end
  end

  row = row or GLOBAL[low]
  rows[name] = row or false
  return row
end

-- the points of `levels` (a level 2 or 3 is 2 points, a level 1 one) and the worst level among them
local function tally(levels)
  local points, top = 0, 0
  for _, l in ipairs(levels) do
    if l > top then top = l end
    points = points + (l >= 2 and 2 or 1)
  end

  return points, top
end

-- whether `points`/`top` call for a dispel: true, why and whether a level 3 calls for it, or false
local function verdict(points, top, low_health)
  if top >= 3 then return true, "a level 3 debuff", true end
  local need = low_health and NEED_LOW or NEED
  if points >= need then return true, ("%d points of %d"):format(points, need) end
  return false
end

local function decide(levels, low_health)
  local points, top = tally(levels)
  return verdict(points, top, low_health)
end

-- the row of a debuff named `name` on `ent`, if it is one and not counted yet (`seen`). A hero's
-- own modifier of that name isn't a debuff (Haze's own Fixation watcher)
local function debuff_row(ent, name, seen)
  local row = name and not seen[name] and find(name)
  if row and row.key and row.key:sub(1, 8) ~= "upgrade_" and U.find_ability(ent, row.key) then
    return nil
  end

  return row
end

-- Whether debuff `m` counts now: not about to end, and a stacking one only at its max. Notes stacks
-- for Debug Mode (yours only: allies' would flood it).
local function counts(ent, m, name, row, left, stacks)
  if left ~= 0 and left < MIN_LEFT then return false end
  if not row[3] then return true end

  local n, max = tonumber(U.field(m, "m_iStackCount")), tonumber(U.field(m, "m_iMaxStackCount"))
  if ent == S.me and debugging() then
    local s = stacks[name] or { 0 }
    s[1], s[2] = math.max(s[1], n or 0), max and max > 1 and max or row[3]
    stacks[name] = s
  end

  local need = max and max > 1 and max or type(row[3]) == "number" and row[3] or nil
  return n ~= nil and need ~= nil and n >= need
end

-- the debuffs on `ent` (you, or an ally) now: their levels, their names for the log, and the least
-- time a level 3 has left
local function read(ent)
  local levels, names, seen, short, stacks = {}, {}, {}, nil, {}
  local mods = U.try(ent, "get_modifiers")
  if type(mods) == "table" then
    for _, m in ipairs(mods) do
      local name = U.try(m, "get_name")
      local row = debuff_row(ent, name, seen)
      local left = row and (tonumber(U.try(m, "get_remaining_duration")) or 0)
      if row and counts(ent, m, name, row, left, stacks) then
        seen[name] = true
        if row[2] >= 3 and left > 0 and (not short or left < short) then short = left end
        levels[#levels + 1] = row[2]
        names[#names + 1] = ("%s (%d, %.1f s left)"):format(name, row[2], left)
      end
    end
  end

  for name, s in pairs(stacks) do
    if stack_logged[name] ~= s[1] then
      stack_logged[name] = s[1]
      U.log("dispel: %s at %.0f of %s stacks", name, s[1], tostring(s[2]))
    end
  end

  return levels, names, short
end

-- The first of U.DISPEL_ITEMS you own, ticked in Debuff Removal (unread counts as on), that is
-- ready: the item and its row. With `for_ally`, only `self` rows; never `skip`. With none ready,
-- nil and the name of the first you own.
local function pick(for_ally, skip)
  local owned
  for _, it in ipairs(U.DISPEL_ITEMS) do
    local on = U.try(ui.sp_dispel, "Get", it.name) ~= false
    local item = it ~= skip and (it.self or not for_ally) and on and U.find_ability(S.me, it.key)
    if item then
      owned = owned or it.name
      local ok, ready = pcall(HERO_LIB.is_ability_ready, item)
      if ok and ready == true then return item, it end
    end
  end

  return nil, owned
end

-- the allies Divine Barrier can be cast on (in Debug Mode, how many pass each test, said when it
-- changes)
local function allies(item, it)
  local range = item and it and it.range and (U.own_range(item, it) * 0.95) or ALLY_RANGE
  local out, me_h = {}, U.handle(S.me)
  local me_o = U.try(S.me, "get_origin")
  local eyes = me_o and Vector(me_o.x, me_o.y, me_o.z + CFG.HEAD)
  local fov = U.try(ui.sp_fov, "Get")
  local n_other, n_team, n_range, n_arc = 0, 0, 0, 0
  for _, u in ipairs(U.units()) do
    if u.kind == "hero" and u.h ~= me_h then
      n_other = n_other + 1
      if u.mine then
        n_team = n_team + 1
        local b = U.try(u.e, "get_origin")
        local d = b and U.dist_to_me(b)
        if d and d <= range then
          n_range = n_range + 1
          if not (fov and fov < 360) or U.in_view(u.e, fov) then
            n_arc = n_arc + 1
            local f = eyes and U.trace_fraction(eyes, Vector(b.x, b.y, b.z + CFG.BODY_Z), nil, true)
            if eyes and (f == nil or f >= 0.99) then
              out[#out + 1] = u.e
            end
          end
        end
      end
    end
  end

  if debugging() then
    local said = ("%d other heroes, %d on your team, %d within %.0f m, %d in the Dodge Arc, %d in sight"):format(
      n_other, n_team, n_range, range / CFG.UNITS_PER_M, n_arc, #out)
    if said ~= allies_logged then
      allies_logged = said
      U.log("dispel: allies: %s", said)
    end
  end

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
  t.by = best.short and S.now + best.short - MIN_LEFT - SCAN_EVERY or nil
end

local function strip_times(s)
  return (s:gsub(", [%d.]+ s left", ""))
end

-- Your own dispel: the debuffs on you, unless it was just pressed (its purge may not show yet).
local function scan_me(item, it)
  local levels, names, short = read(S.me)
  -- abs: curtime restarts on each map
  if #levels == 0 or abs(S.now - ME.pressed_at) < PRESS_EVERY then return nil end

  local hp = U.health_share(S.me)
  local low = hp ~= nil and hp <= CFG.LOW_HEALTH
  local ok, why, urgent = decide(levels, low)
  local on = table.concat(names, ", ")
  local same = strip_times(on) -- without the times: said once, not every read
  if not ok and debugging() and same ~= held_logged then
    U.log("dispel: held, not enough yet: %s", on)
  end

  held_logged = same
  if ok and item then
    return { why = why .. ": " .. on, short = short, low = low, urgent = urgent }
  end

  -- once a second, whatever is on you: an aura's debuff coming and going makes each read a new list
  local told_lately = told_what == "cd" .. same or abs(S.now - (told_at or -math.huge)) <= 1
  if ok and debugging() and not told_lately then
    U.log("dispel: wanted, but %s isn't ready, %s: %s", it, why, on)
    told_what, told_at = "cd" .. same, S.now
  end

  return nil
end

-- weighs ally `a` against `best` so far: the most dangerous debuffs first (score), of two alike the
-- one lower on health; only one whose debuffs call for a dispel
local function weigh_ally(a, best)
  local levels, names, short = read(a)
  if debugging() then
    local h, on = U.handle(a) or 0, strip_times(table.concat(names, ", "))
    if ally_logged[h] ~= on then
      ally_logged[h] = on
      U.log("dispel: ally %s has %s", tostring(h), on ~= "" and on or "no debuffs it knows")
    end
  end

  if #levels == 0 then return best end
  local points, top = tally(levels)
  local score, hp = top * 100 + points, U.health_share(a) or 1
  if best and (score < best.score or score == best.score and hp >= best.hp) then return best end

  local low = hp <= CFG.LOW_HEALTH
  local ok, why, urgent = verdict(points, top, low)
  if not ok then return best end

  return {
    ent = a, score = score, hp = hp, short = short, low = low, urgent = urgent,
    why = ("%s, on an ally at %d%% health: %s"):format(why, math.floor(hp * 100 + 0.5),
      table.concat(names, ", ")),
  }
end

-- reads you, and your allies with an item ready for them, and sets ME and ALLY
local function scan()
  ME.go, ALLY.go = false, false
  local item, it = pick()
  if not (item or it) then return end -- none owned

  local mine = scan_me(item, it)
  local for_ally, for_ally_it = pick(true, mine and it or nil)
  if debugging() and (for_ally ~= nil) ~= ally_item_logged then
    ally_item_logged = for_ally ~= nil
    U.log("dispel: an item to cast on allies is %s",
      for_ally and "ready: reading their debuffs" or "not ready: allies not read")
  end

  local best
  if for_ally then
    for _, a in ipairs(allies(for_ally, for_ally_it)) do best = weigh_ally(a, best) end
  end

  set(ME, mine)
  set(ALLY, best)
end

-- silent aim at an ally's chest; `on_aimed` runs when the aim is on him
local function aim_at(cmd, ally, item, on_aimed)
  local o = U.try(ally, "get_origin")
  return o and U.silent_aim(cmd, Vector(o.x, o.y, o.z + CFG.BODY_Z), ally, item, on_aimed) or nil
end

-- An item pressed at an ally only brings up its targeting cone, so the cast is confirmed with left
-- clicks: aimed at him on through CONFIRM, until its buff is on him, a click on every other command
-- until the cast is taken (CLICK_FOR at most).
local function confirming(cmd)
  local c = confirm
  if not c then return false end

  local alive = U.valid(c.ally) and U.try(c.ally, "is_alive") == true
  local item = alive and U.find_ability(S.me, c.key)
  local ok, delay = pcall(HERO_LIB.is_ability_in_cast_delay, item)
  delay = item and ok and delay == true
  if delay and not c.taken then c.taken = abs(S.now - c.at) end

  local landed = item and (not c.had and U.has_modifier(c.ally, c.buff)
    or c.had and c.taken and not delay) or false
  if not item or landed or abs(S.now - c.at) > CONFIRM then
    confirm = nil
    if debugging() then
      U.log("dispel: %s %s, %d click(s) in %.2f s, cast delay seen %s", c.name,
        landed and "is on the ally" or "did not go on the ally", (c.n + 1) // 2,
        abs(S.now - c.at), c.taken and ("%.2f s after the press"):format(c.taken) or "never")
    end

    return false
  end

  local clicking = not c.taken and abs(S.now - c.at) <= CLICK_FOR
  aim_at(cmd, c.ally, item, function()
    if not clicking then return end
    c.n = c.n + 1
    U.confirm_click(cmd, c.n)
  end)
  return true
end

-- Whether track `t`'s wait is up: how long it waited and a note for the log, or nil.
local function due(t)
  -- abs: curtime restarts on each map
  if not t.go then
    if t.last and abs(S.now - t.last) > GRACE then t.since, t.last = nil, nil end
    return nil
  end

  if not t.since then
    t.since, t.react = S.now, REACT_MIN + math.random() * (REACT_MAX - REACT_MIN)
  end

  if t.urgent and t.react > URGENT_MAX then
    t.react = URGENT_MIN + math.random() * (URGENT_MAX - URGENT_MIN)
  end

  t.last = S.now
  local waited = abs(S.now - t.since)
  local last_call = t.by ~= nil and S.now >= t.by and waited >= REACT_MIN
  if waited < t.react and not last_call or abs(S.now - t.pressed_at) < PRESS_EVERY then
    return nil
  end

  return waited, waited < t.react and " (a level 3 was running out)" or ""
end

-- "Cannot be used while Stunned or Slept": whether you are, and the press would be lost
local function held_by_stun(waited)
  local st = EModifierState
  if not (st and U.try(S.me, "has_any_modifier_state", st.MODIFIER_STATE_STUNNED,
    st.MODIFIER_STATE_IS_ASLEEP) == true) then
    return false
  end

  local since = ME.since or ALLY.since
  if debugging() and told_what ~= since then
    U.log("dispel: wanted, but you are stunned or asleep, %s", waited and ME.why or ALLY.why)
  end

  told_what = since
  return true
end

-- your own dispel, pressed once its wait is up; re-reads debuffs first
local function press_mine(cmd, waited, early)
  local item, it = pick()
  if not item then return end
  if not decide(read(S.me), ME.low) then
    ME.go = false
    return
  end

  ME.pressed_at, ME.go, ME.since, ME.last = S.now, false, nil, nil
  HERO_LIB.cast_ability(cmd, S.me, item, it.self) -- `self`: the alternate cast, on yourself
  U.hud_note("dispel", it.name, "Dispelled", it.image)
  if debugging() then
    U.log("dispel: %s pressed after %.2f s%s, %s", it.name, waited, early, ME.why)
  end
end

-- An ally's dispel: aimed at him every command until aimed, then pressed and confirmed with clicks.
local function press_ally(cmd, waited, early)
  local item, it = pick(true)
  if not item then return end

  local ally, why = ALLY.ent, ALLY.why
  if not U.valid(ally) or U.try(ally, "is_alive") ~= true or not decide(read(ally), ALLY.low) then
    ALLY.go = false
    return
  end

  local status = aim_at(cmd, ally, item, function()
    ALLY.pressed_at, ALLY.go, ALLY.since, ALLY.last = S.now, false, nil, nil
    HERO_LIB.cast_ability(cmd, S.me, item)
    U.hud_note("dispel", it.name, "Ally Dispelled", it.image)
    confirm = { ally = ally, key = it.key, name = it.name, buff = it.buff, at = S.now, n = 0,
      had = U.has_modifier(ally, it.buff) }
    if debugging() then
      U.log("dispel: %s pressed at an ally after %.2f s%s, %s", it.name, waited, early, why)
    end
  end)
  if not status then
    ALLY.go = false
    return
  end

  local key = "aim" .. tostring(status) .. tostring(ALLY.since)
  if debugging() and told_what ~= key then
    told_what = key
    U.log("dispel: aiming %s at an ally, aim status %s", it.name, tostring(status))
  end
end

-- On each command: presses a debuff removal item when the debuffs on you, or on an ally, call for it.
local function steer(cmd)
  if not S.me or S.evade_cmd == cmd or confirming(cmd) then return end

  if abs(S.now - scanned_at) >= SCAN_EVERY then
    scanned_at = S.now
    scan()
  end

  local waited, early = due(ME)
  local a_waited, a_early = due(ALLY)
  if not (waited or a_waited) or held_by_stun(waited) then return end

  if waited then return press_mine(cmd, waited, early) end
  if ME.go then return end -- an ally's never before yours
  press_ally(cmd, a_waited, a_early)
end

return {
  steer = steer,
}
