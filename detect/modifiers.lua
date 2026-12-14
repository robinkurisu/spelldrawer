-- The per-frame modifier poll: catches a dash or leap the moment its modifier comes on a
-- hero, and keeps charges, which have no modifier, alive.

local U = require("utils.all")
local P = require("detect.predict")

local S = U.state
local try = U.try
local valid = U.valid
local handle = U.handle

local in_cast = require("detect.caster").in_cast
local pawn_id = require("detect.caster").pawn_id
local modifier_group = require("detect.groups").modifier_group

local mod_on = {} -- hero handle -> spell id -> whether its modifier was on at the last read
local prev_on = {} -- the same, as read the last time: to tell a modifier just come on

-- modifier names repeat every read: lower each spelling once, not once per read per hero
local lower_cache = {}

local function lower_of(name)
  if not name or name == "" then
    return nil
  end

  local low = lower_cache[name]
  if not low then
    low = name:lower()
    lower_cache[name] = low
  end

  return low
end

-- whether `s`'s modifier was on hero `h` at the last read
local function is_on(h, s)
  local on = mod_on[h or 0]
  return on and on[s.id]
end

-- whether spell `s` can be on a hero of id `id` (0: unread): another hero's spell isn't looked up
-- on him; a `carried` one is worn off someone's cast
local function wearable(s, id)
  return s.carried or not (id > 0 and s.hero_id and id ~= s.hero_id)
end

-- lowered modifier name -> the mod spells whose `modifier_low` it holds. Names are few and
-- fixed, so each is matched against the spell list once, and every read after is a hash look-up
-- (was: every spell's key searched in every name, spells x names, every read)
local hit_cache, hit_for = {}, nil

local function name_hits(low)
  local hit = hit_for and hit_cache[low]
  if hit == nil and hit_for then
    hit = {}
    for _, s in ipairs(hit_for) do
      if s.modifier_low and low:find(s.modifier_low, 1, true) then
        hit[#hit + 1] = s
      end
    end

    hit_cache[low] = hit
  end

  return hit
end

-- records which modifier spells are on hero `e`; whether one just came on
local function read_modifiers(e)
  local h = handle(e) or 0
  local on_e = mod_on[h]
  if not on_e then
    on_e = {}
    mod_on[h] = on_e
  end

  local id = pawn_id(e)

  -- what was on at the last read, then cleared, so a spell seen no more reads off
  local prev = prev_on[h]
  if not prev then
    prev = {}
    prev_on[h] = prev
  end

  for _, s in ipairs(S.mod_spells or {}) do
    prev[s.id] = on_e[s.id] == true
    on_e[s.id] = false
  end

  local started = false
  local mods = valid(e) and try(e, "get_modifiers")
  if type(mods) == "table" then
    for _, m in ipairs(mods) do
      local low = lower_of(try(m, "get_name"))
      if low then
        for _, s in ipairs(name_hits(low) or {}) do
          if wearable(s, id) then
            if not prev[s.id] then
              started = true
            end

            on_e[s.id] = true
          end
        end
      end
    end
  end

  return started
end

-- Every frame: whether a modifier spell just came on a hero, so the scan runs now instead of up
-- to 0.25 s late. Only the moment it appears counts, or an out-of-range hero would force a scan
-- every frame.
local function modifier_started()
  local started = false
  for _, e in ipairs(S.mod_pawns or S.pawns or {}) do
    if read_modifiers(e) then
      started = true
    end
  end

  return started
end

-- the active spells the modifier poll looks for: those with a `modifier` or a `windup`
local function modifier_spells(spells)
  local list = {}
  for _, s in ipairs(spells) do
    if s.modifier or s.windup then
      s.modifier_low = s.modifier and (s.modifier_low or s.modifier:lower())
      table.insert(list, s)
    end
  end

  hit_cache, hit_for = {}, list
  return list
end

-- The enemies the per-frame modifier poll reads: those a modifier spell can be on, by hero id or
-- by holding its ability. Yours and allies' are never drawn, and reading everyone was costly.
local function modifier_pawns()
  local ids = {}
  local holds = {}
  local any_hero = false

  for _, s in ipairs(S.mod_spells) do
    if s.hero_id then
      ids[s.hero_id] = true
    else
      any_hero = true
    end

    for _, e in ipairs(S.holders[s] or {}) do
      holds[e] = true
    end

    -- `carried` (Air Drop): worn by whoever its caster dropped, so anyone while an enemy plays her
    for _, p in ipairs(s.carried and S.pawns or {}) do
      if pawn_id(p) == s.hero_id and HERO_LIB.is_same_team(S.me, p) ~= true then
        any_hero = true
      end
    end
  end

  local list = {}
  for _, p in ipairs(S.pawns) do
    local id = pawn_id(p)
    local can_wear = any_hero or id <= 0 or ids[id] or holds[p]
    if can_wear and HERO_LIB.is_same_team(S.me, p) ~= true then
      table.insert(list, p)
    end
  end

  return list
end

-- whether this frame's modifier poll already read these same heroes and spells
local function same_poll(old_pawns, old_spells)
  if not (old_pawns and old_spells) then
    return false
  end

  if #old_pawns ~= #S.mod_pawns or #old_spells ~= #S.mod_spells then
    return false
  end

  for i = 1, #old_spells do
    if old_spells[i] ~= S.mod_spells[i] then
      return false
    end
  end

  for i = 1, #old_pawns do
    if handle(old_pawns[i]) ~= handle(S.mod_pawns[i]) then
      return false
    end
  end

  return true
end

-- whether a charge's own shot has been seen with a lane since the charge began
local function own_shot_seen(g)
  for _, o in pairs(S.groups) do
    local same = o.spell == g.spell and o ~= g and handle(o.owner) == handle(g.owner)
    if same and not o.mod and o.path and o.first >= g.charge_at then
      return true
    end
  end

  return false
end

-- a charge (`charge_max`) has no modifier, so it keeps its own group alive
local function hold_charge(g)
  g.mod_at = S.now
  g.last = S.now

  -- a dive's fan (`dive_speed`, Ground Strike) follows where his aim takes him now
  if g.dive and S.now < g.dive.at then
    local land, yaw = P.dive_land(g.caster, g.spell)
    if land then
      g.dive.o = land
      g.dive.yaw = yaw
    end
  end

  -- once its own shot is seen, the guess along his aim is over
  if g.spell.projectile and own_shot_seen(g) then
    g.charge_until = S.now
  end
end

-- starts or renews `s`'s group on each near hero who has its modifier on, or is casting it
local function poll_holders(s)
  for _, e in ipairs(S.holders[s] or {}) do
    local h = valid(e) and handle(e)
    if h and S.near[h] then
      -- a cast delay is shorter than a scan
      local casting = (s.aim or s.windup) and in_cast(e, s)
      if is_on(h, s) or casting then
        modifier_group(S.groups, s, e, S.now, casting)
      end
    end
  end
end

-- Every frame, after X.scan: keeps charges alive, and catches modifiers on the heroes the scan
-- listed. A dash can start and end between two scans (Leaping Slash's takes 0.15 s).
local function track_modifiers()
  for _, g in pairs(S.groups) do
    if g.charge_until and S.now < g.charge_until and valid(g.caster) then
      hold_charge(g)
    end
  end

  for _, s in ipairs(S.mod_spells or {}) do
    poll_holders(s)
  end
end

return {
  track_modifiers = track_modifiers,
  is_on = is_on,
  wearable = wearable,
  modifier_started = modifier_started,
  modifier_spells = modifier_spells,
  modifier_pawns = modifier_pawns,
  same_poll = same_poll,
}
