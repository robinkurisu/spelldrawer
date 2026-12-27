-- Heroes' abilities and their values: an ability found by name (and kept a moment), a property of
-- it as the game scales it for him, an Expansion item's range bonus, and a line spell's reach.

local U = require("utils.base")

-- Greater Expansion (+30% range and effect radius on all its holder's abilities and items) and
-- Mystic Expansion (+20% on the one ability it is imbued in), greatest first.
-- shortcut: Mystic's imbued ability isn't read, so it widens all its holder's spells, and the
-- Enhanced stones (+50%, +35%) count as the base ones; read them if drawings come out wrong
local EXPANSIONS = {
  { "upgrade_tech_range", 1.3, "Greater Expansion" },
  { "upgrade_magic_reach", 1.2, "Mystic Expansion" },
}

local ab_cache = {} -- hero handle -> key -> { t, slot or idx; neither: not found }
local tokens = {} -- ability or item name -> its utils.subclass_id token
local value_logged = {} -- hero handle .. spell id .. prop -> what Debug Mode last said of its size

-- the ability of `e` whose name contains `key`, and where it was found: its slot, or its index in
-- the full list (an enemy's slots can read empty; his full list may still hold it, upgrades and
-- all)
local function find_ability(e, key)
  for _, slot in ipairs(U.SLOTS) do
    local ab = U.try(e, "get_ability_by_slot", slot)
    local name = ab and U.try(ab, "get_name")
    if name and name:find(key, 1, true) then
      return ab, slot
    end
  end

  local all = U.try(e, "get_abilities")
  for i, ab in ipairs(type(all) == "table" and all or {}) do
    local name = U.try(ab, "get_name")
    if name and name:find(key, 1, true) then
      return ab, nil, i
    end
  end

  return nil
end

-- the ability where cache entry `c` says `key` was (read anew and checked by name), or nil
local function cached_ability(e, c, key)
  local ab
  if c.slot then
    ab = U.try(e, "get_ability_by_slot", c.slot)
  else
    local all = U.try(e, "get_abilities")
    ab = type(all) == "table" and all[c.idx] or nil
  end

  local name = ab and U.try(ab, "get_name")
  if name and name:find(key, 1, true) then
    return ab
  end

  return nil
end

-- The ability of `e` whose name contains `key` (a substring), or nil. Where it is (or that it
-- isn't) is kept AB_KEEP per hero and key, as the search is 8 protected calls or more; never the
-- ability itself, which stopped answering as one once kept past its frame.
-- shortcut: an ability or item a hero gains or loses is seen up to AB_KEEP late; lower it if a
-- just-bought Counterspell must count at once
function U.find_ability(e, key)
  local h, now = U.handle(e), U.state.now
  if not h then
    return (find_ability(e, key))
  end

  local per = ab_cache[h]
  if not per then
    per = {}
    ab_cache[h] = per
  end

  local c = per[key]
  -- abs: curtime restarts on each map
  if c and math.abs(now - c.t) < U.CFG.AB_KEEP then
    if not (c.slot or c.idx) then
      return nil
    end

    local ab = cached_ability(e, c, key)
    if ab then
      return ab
    end
  end

  local ab, slot, idx = find_ability(e, key)
  per[key] = { t = now, slot = slot, idx = idx }
  return ab
end

-- utils.subclass_id token of an exact ability or item name, nil when there is none (no utils)
local function token(name)
  if not tokens[name] and utils then
    local ok, t = pcall(utils.subclass_id, name)
    if ok and type(t) == "number" then
      tokens[name] = t
    end
  end

  return tokens[name]
end

-- A spell's ability property as a plain number, or nil when missing (a misspelled one reads as 0),
-- and where it was read: his live ability, or the game's scaled value for him. An enemy's live
-- ability seldom reads; the player read is documented to take in his upgrades and items.
function U.ability_number(owner, spell, prop)
  if not (prop and spell.ability) then
    return nil
  end

  local ab = U.find_ability(owner, spell.ability)
  local v, src = ab and tonumber(U.try(ab, "get_scaled_property", prop)), "his ability"
  if not (v and v > 0) and owner and utils then
    local t = token(spell.ability) -- `ability` is a substring for some spells: no token, no read
    if t then
      local ok, r = pcall(utils.get_scaled_ability_property, owner, t, prop)
      v, src = ok and tonumber(r) or nil, "the game's scaled value for him"
    end
  end

  if v and v <= 0 then
    return nil
  end

  return v, v and src
end

-- An Expansion `owner` holds: its range factor and name; 1 and nil for none. An enemy's items
-- aren't in his ability list, so his inventory is asked with has_item_by_id, which works for other
-- players.
local function expansion(owner)
  if not owner then
    return 1, nil
  end

  for _, it in ipairs(EXPANSIONS) do
    local t = token(it[1])
    if t and U.try(owner, "has_item_by_id", t) or U.find_ability(owner, it[1]) then
      return it[2], it[3]
    end
  end

  return 1, nil
end

-- Debug Mode: where an enemy's spell size `out` came from (`what`), each time it changes; yours and
-- allies' are left out, as the other spell logs leave them
local function log_value(owner, spell, prop, h, out, what)
  local key = tostring(h) .. spell.id .. tostring(prop)
  if value_logged[key] == what then
    return
  end

  value_logged[key] = what
  local okid, id = pcall(HERO_LIB.get_hero_id, owner)
  U.log("%s %s: %.1f m for hero %s, %s", spell.name, tostring(prop or "size"),
    out / U.CFG.UNITS_PER_M, okid and tostring(id) or "?", what)
end

-- A spell's ability property in world units, or `default_m` meters; values under
-- max(50, default_m * 10) are taken as meters (an upgraded 60 m Hook or the 600 m Rallying Charge
-- reads in meters, not units). A value read is the game's own, items and all; only a default is
-- widened by an Expansion.
function U.ability_value(owner, spell, prop, default_m)
  local v, src = U.ability_number(owner, spell, prop)
  if v and v < math.max(50, (default_m or 0) * 10) then
    v = v * U.CFG.UNITS_PER_M
  end

  local k, item = 1, nil
  if not v then
    k, item = expansion(owner)
  end

  local out = v or default_m * U.CFG.UNITS_PER_M * k
  local h = U.state.debug and owner and U.handle(owner)
  if h and not U.same_team(owner, true) then
    local what = v and ("read from " .. src) or item and ("%g m default +%d%% %s"):format(default_m,
      math.floor((k - 1) * 100 + 0.5), item) or "default"
    log_value(owner, spell, prop, h, out, what)
  end

  return out
end

-- Reads one or more property names from a live ability `ab` (first positive number wins).
local function scaled_prop(ab, prop)
  if not (ab and prop) then return nil end
  if type(prop) == "table" then
    for _, name in ipairs(prop) do
      local v = tonumber(U.try(ab, "get_scaled_property", name))
      if v and v > 0 then return v end
    end
    return nil
  end
  local v = tonumber(U.try(ab, "get_scaled_property", prop))
  return (v and v > 0) and v or nil
end

-- Live scaled duration (seconds) of one of your own abilities (`ab`), or `entry.dur` when unread
-- or outside reasonable bounds.
function U.own_duration(ab, entry)
  local base = entry and entry.dur or 0
  if not (ab and entry and entry.dur_prop and base > 0) then return base end
  local v = scaled_prop(ab, entry.dur_prop)
  if v and v >= base * 0.5 and v <= base * 3.0 then return v end
  return base
end

-- Live scaled range (world units) of one of your own abilities/items (`ab`), taking upgrades,
-- spirit scaling and Expansion items into account. Falls back to `entry.range` widened by any
-- Expansion item you own when the live property isn't available.
function U.own_range(ab, entry)
  local upm = U.CFG.UNITS_PER_M
  local base_m = entry and entry.range or 0
  local base_u = base_m * upm
  if not entry or base_m <= 0 then return base_u end

  local v
  if ab and entry.range_prop then
    local raw = scaled_prop(ab, entry.range_prop)
    if raw then
      v = raw < math.max(50, base_m * 10) and (raw * upm) or raw
      if entry.range_offset then v = v + entry.range_offset * upm end
    end
  elseif ab and entry.speed_prop and entry.dur_prop then
    local spd = scaled_prop(ab, entry.speed_prop)
    local dur = U.own_duration(ab, entry)
    if spd and dur > 0 then
      v = (spd < 200 and (spd * upm) or spd) * dur
    end
  end

  if v and v >= base_u * 0.5 and v <= base_u * 3.0 then
    return v
  end

  local k = expansion(U.state.me)
  return base_u * k
end

-- How far a line spell's lane reaches, in units: its `range`; for a stab he dashes into (`lunge`),
-- from where that dash ends, and on to the stab's round tip, a `width` past its range
function U.line_range(owner, spell)
  local r = U.ability_value(owner, spell, spell.range_prop, spell.range or 30)
  if not spell.lunge then
    return r
  end

  local lunge = U.ability_value(owner, spell, spell.lunge_prop, spell.lunge)
  return r + lunge + (spell.width or 0) * U.CFG.UNITS_PER_M
end

-- Whether ability `ab` is on cooldown, and a Debug Mode reading string. With `check_ready`,
-- `is_ability_ready == false` also counts as down (and is included in the detail string).
function U.ability_cd(ab, check_ready)
  local okc, in_cd = pcall(HERO_LIB.is_ability_in_cd, ab)
  local okr, ready = false, nil
  if check_ready then
    okr, ready = pcall(HERO_LIB.is_ability_ready, ab)
  end

  local state = U.try(ab, "can_be_executed")
  local states = Enum and Enum.AbilityExecuteState
  local down = okc and in_cd == true or state ~= nil and states ~= nil and state == states.COOLDOWN
    or okr and ready == false
  local detail = ""
  if U.state.debug then
    local ready_s = check_ready and (", ready " .. (okr and tostring(ready) or "?")) or ""
    detail = ("in_cd %s, can_be_executed %s%s, get_cooldown %s"):format(
      okc and tostring(in_cd) or "?", tostring(state), ready_s, tostring(U.try(ab, "get_cooldown")))
  end
  return down, detail, okc, okr, state
end
