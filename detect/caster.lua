-- Which spell something is, and who cast it: particle, class and ability matching, a
-- particle's owner, and the hero playing a spell's hero when nothing says.

local U = require("utils.all")
local SPELLS = require("spells.all")
local debugging = require("menu.controls").debugging

local S = U.state
local try = U.try
local field = U.field
local valid = U.valid
local handle = U.handle
local log = U.log

local PAWN = "C_CitadelPlayerPawn"
local OWNER_FIELDS = { "m_hOwnerEntity", "m_hOwner", "m_hCaster", "m_hAbilityOwner", "m_hOwnerPawn", "m_nOwner" }
local CAST_GAP = 0.3 -- s: most from a cast to its carried ring's particle

-- whether the spell is detected: always, unless it has a `ui` that says no
local function enabled(s)
  return not s.ui or s.ui:Get(s.name)
end

-- at most one line every 0.5 s
local function log_throttled(msg, ...)
  if not debugging() or S.now - S.last_log < 0.5 then
    return
  end

  S.last_log = S.now
  log(msg, ...)
end

-- whether `e` is a hero (a player pawn)
local function is_hero(e)
  return try(e, "get_class_name") == PAWN
end

-- whether hero `p` is on the other team: not you, not an ally
local function is_enemy(p)
  return handle(p) ~= handle(S.me) and HERO_LIB.is_same_team(S.me, p) ~= true
end

-- `p` as the log names him: "you", "an ally" or "an enemy"
local function who(p)
  if handle(p) == handle(S.me) then
    return "you"
  end

  if HERO_LIB.is_same_team(S.me, p) == true then
    return "an ally"
  end

  return "an enemy"
end

local casts = {} -- spell -> its `cast_particle`s of the last second, as { pawn, t }
local unread = {} -- spell id -> its ability failed to read (logged once)
local particle_matches = {} -- particle name -> matching entries, worked out once (the registry never changes)
local class_matches = {} -- class|vdata class -> matching entries, worked out once

local CAST_PARTICLES = {} -- entries with a `cast_particle`
local DASH_SPELLS = {} -- entries with a `dash_particle`
local CAST_SOUNDS = {} -- sound name -> the entry with that `cast_sound`

local hero_ids = {} -- hero -> his id, from whichever of his entries has `hero_id`

for _, s in ipairs(SPELLS) do
  hero_ids[s.hero] = hero_ids[s.hero] or s.hero_id
end

for _, s in ipairs(SPELLS) do
  if s.cast_particle then
    table.insert(CAST_PARTICLES, s)
  end

  if s.dash_particle then
    table.insert(DASH_SPELLS, s)
  end

  if s.cast_sound then
    CAST_SOUNDS[s.cast_sound] = s
  end

  s.hero_id = hero_ids[s.hero] -- `hero_id` is written on one entry per hero
end

-- the spells whose menu toggle is on, in registry order
local function active_spells()
  local list = {}
  for _, s in ipairs(SPELLS) do
    if enabled(s) then
      table.insert(list, s)
    end
  end

  return list
end

-- whether `str` contains any of `keys`, ignoring case; nil if not. No table built per call: it
-- runs per matched particle every scan
local function match_text(str, keys)
  if not str or str == "" or not keys then
    return nil
  end

  local low = str:lower()
  for i = 1, #keys do
    if low:find(keys[i], 1, true) then
      return true
    end
  end

  return nil
end

-- the first of `list` in `active` (any, without it)
local function first_active(list, active)
  for _, s in ipairs(list) do
    if not active or active[s] then
      return s
    end
  end

  return nil
end

-- the first entry (of `active`, if given) a particle name matches; worked out once per name
local function match_particle(name, active)
  if type(name) ~= "string" or name == "" then
    return nil
  end

  local list = particle_matches[name]
  if not list then
    list = {}
    for _, s in ipairs(SPELLS) do
      if match_text(name, s.particles) and not match_text(name, s.skip) then
        table.insert(list, s)
      end
    end

    particle_matches[name] = list
  end

  return first_active(list, active)
end

-- the first entry (of `active`, if given) an entity's class or vdata class matches
local function match_class(e, cls, active)
  local vdata = try(e, "get_vdata_class_name") or ""
  local key = cls .. "|" .. vdata

  local list = class_matches[key]
  if not list then
    list = {}
    for _, s in ipairs(SPELLS) do
      if match_text(cls, s.classes) or match_text(vdata, s.classes) then
        table.insert(list, s)
      end
    end

    class_matches[key] = list
  end

  return first_active(list, active)
end

-- whether a class is named by some entry's `classes`
local function class_named(cls)
  for _, s in ipairs(SPELLS) do
    if match_text(cls, s.classes) then
      return true
    end
  end

  return false
end

-- Whether ability `ab` is in its cast delay or, unless `delay_only`, channeling. Protected: a
-- slot can hold something HERO_LIB can't read, which used to abort the whole scan.
local function ab_casting(ab, s, delay_only)
  local ok, on = pcall(HERO_LIB.is_ability_in_cast_delay, ab)
  if ok and on ~= true and not delay_only then
    ok, on = pcall(HERO_LIB.is_channeling_ability, ab)
  end

  if not ok and not unread[s.id] then
    unread[s.id] = true
    log("%s: its ability didn't read as one (a %s, class %s, name %s): %s", s.name, type(ab),
      tostring(try(ab, "get_class_name")), tostring(try(ab, "get_name")), tostring(on))
  end

  return ok and on == true
end

-- the first of `spells` ability `ab` is and is casting
local function ability_cast(ab, spells)
  local name = try(ab, "get_name") or ""
  for _, s in ipairs(spells) do
    if s.ability and name:find(s.ability, 1, true) and ab_casting(ab, s) then
      return s
    end
  end

  return nil
end

-- the first of `spells` hero `e` is casting
local function casting_spell(e, spells)
  for _, slot in ipairs(U.SLOTS) do
    local ab = try(e, "get_ability_by_slot", slot)
    local s = ab and ability_cast(ab, spells)
    if s then
      return s
    end
  end

  return nil
end

-- whether `e` is casting `s`; a `windup` shot counts only its cast delay (its channel is the
-- flight)
local function in_cast(e, s)
  local ab = s.ability and U.find_ability(e, s.ability)
  return ab ~= nil and ab_casting(ab, s, s.windup)
end

-- the entity that owns `e`, by its owner fields
local function owner_of(e)
  for _, f in ipairs(OWNER_FIELDS) do
    local h = field(e, f)
    if type(h) == "table" then
      h = field(h, "m_Value")
    end

    h = tonumber(h)

    if h and h ~= 0 and h ~= 0xFFFFFFFF then
      local o = entity_list.by_handle(h)
      if valid(o) then
        return o
      end
    end
  end

  return nil
end

-- the hero an entity belongs to, followed up its owner chain
local function resolve_owner(e)
  for _ = 1, 8 do
    if not e then
      return nil
    end

    if is_hero(e) then
      return e
    end

    e = owner_of(e)
  end

  return nil
end

-- a hero's id, 0 when it doesn't read; cached by handle until the next scan
local function pawn_id(pawn)
  local h = handle(pawn)
  local id = h and S.pawn_ids[h]
  if id then
    return id
  end

  local ok, raw = pcall(HERO_LIB.get_hero_id, pawn)
  id = ok and tonumber(raw) or 0
  if h and id > 0 then
    S.pawn_ids[h] = id
  end

  return id
end

-- Whether `pawn` is known not to be `spell`'s caster, making its particle an on-hit effect on a
-- victim. Decided by hero id when it reads, else by his abilities; a hero with no readable
-- ability at all (often an enemy) is not ruled out.
local function lacks_ability(pawn, spell)
  local id = pawn_id(pawn)
  if id > 0 and spell.hero_id then
    return id ~= spell.hero_id
  end

  if not spell.ability or U.find_ability(pawn, spell.ability) ~= nil then
    return false
  end

  for _, slot in ipairs(U.SLOTS) do
    if try(pawn, "get_ability_by_slot", slot) ~= nil then
      return true
    end
  end

  return false
end

-- notes hero `e` as a holder of each of `spells` whose ability is `ability_name`
local function add_holder(e, ability_name, spells)
  for _, s in ipairs(spells) do
    if s.ability and ability_name:find(s.ability, 1, true) then
      S.holders[s] = S.holders[s] or {}
      table.insert(S.holders[s], e)
    end
  end
end

-- S.holders[spell]: the heroes whose readable slots hold it
local function note_holders(e, spells)
  for _, slot in ipairs(U.SLOTS) do
    local ab = try(e, "get_ability_by_slot", slot)
    local name = ab and try(ab, "get_name")
    if name then
      add_holder(e, name, spells)
    end
  end
end

-- An `item` is anyone's: the nearest enemy holding it, else the nearest enemy.
-- shortcut: a guess when two enemies hold it or none reads; only the drawn line goes by him
local function nearest_enemy_with(spell)
  local me = try(S.me, "get_origin")
  local best
  local best_d = math.huge

  for _, p in ipairs(S.pawns or {}) do
    local o = me and valid(p) and is_enemy(p) and try(p, "get_origin")
    if o then
      local holds = U.find_ability(p, spell.ability)
      local d = (o.x - me.x) ^ 2 + (o.y - me.y) ^ 2 + (holds and 0 or 1e12)
      if d < best_d then
        best = p
        best_d = d
      end
    end
  end

  return best
end

-- every hero's id, for the log when none is the spell's
local function hero_ids_text()
  local ids = {}
  for _, p in ipairs(S.pawns or {}) do
    table.insert(ids, tostring(pawn_id(p)))
  end

  return table.concat(ids, " ")
end

-- Who cast `spell` when its particle or entity doesn't say: the hero playing its hero (a match
-- has each hero once), else whoever holds its ability. Anyone beats you, so a sandbox bot
-- playing your hero gets its own tells.
-- shortcut: with your hero on both sides, your own unowned tells draw as the other's
local function known_caster(spell)
  if spell.item then
    return nearest_enemy_with(spell)
  end

  local mine
  for _, p in ipairs(S.pawns or {}) do
    if pawn_id(p) == spell.hero_id and valid(p) then
      if handle(p) ~= handle(S.me) then
        return p
      end

      mine = p
    end
  end

  if mine then
    return mine
  end

  local holder
  for _, p in ipairs(S.holders[spell] or {}) do
    if not holder or handle(holder) == handle(S.me) then
      holder = p
    end
  end

  if debugging() then
    log_throttled("%s: no hero has id %s (ids: %s), %s", spell.name, tostring(spell.hero_id),
      hero_ids_text(), holder and ("holder " .. who(holder)) or "no holder either")
  end

  return valid(holder) and holder or nil
end

-- Whose a `carried` ring (Sticky Bomb) is: the hero whose `cast_particle` came within CAST_GAP
-- of it and who isn't carrying it. false: yours or an ally's (not drawn); nil: no cast seen yet.
local function cast_of(ev)
  local list = casts[ev.spell] or {}
  local carrier = handle(ev.ent)

  for i = #list, 1, -1 do
    local c = list[i]
    local close = math.abs(c.t - ev.first) <= CAST_GAP
    if close and valid(c.pawn) and handle(c.pawn) ~= carrier then
      return is_enemy(c.pawn) and c.pawn
    end
  end

  return nil
end

-- `cast_particle`: records who cast it and when, for cast_of
local function note_cast_particle(low, owner)
  for _, s in ipairs(CAST_PARTICLES) do
    if low:find(s.cast_particle, 1, true) then
      local list = casts[s] or {}
      while list[1] and math.abs(S.now - list[1].t) > 1 do
        table.remove(list, 1)
      end

      table.insert(list, { pawn = owner, t = S.now })
      casts[s] = list
    end
  end
end

return {
  PAWN = PAWN,
  enabled = enabled,
  log_throttled = log_throttled,
  is_hero = is_hero,
  is_enemy = is_enemy,
  who = who,
  DASH_SPELLS = DASH_SPELLS,
  CAST_SOUNDS = CAST_SOUNDS,
  active_spells = active_spells,
  match_text = match_text,
  match_particle = match_particle,
  match_class = match_class,
  class_named = class_named,
  casting_spell = casting_spell,
  in_cast = in_cast,
  resolve_owner = resolve_owner,
  pawn_id = pawn_id,
  lacks_ability = lacks_ability,
  note_holders = note_holders,
  known_caster = known_caster,
  cast_of = cast_of,
  note_cast_particle = note_cast_particle,
}
