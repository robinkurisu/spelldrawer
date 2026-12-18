-- The particle and modifier callbacks: a spell's particle opens an event the next scan
-- reads; a dash, charge or targeted tell starts its cast at once.

local U = require("utils.all")
local SPELLS = require("spells.all")
local P = require("detect.predict")
local debug_log = require("detect.debuglog")

local CFG = U.CFG
local S = U.state
local try = U.try
local valid = U.valid
local handle = U.handle
local log = U.log
local M = CFG.UNITS_PER_M
local dist = P.dist

local enabled = require("detect.common").enabled
local debugging = require("detect.common").debugging
local log_throttled = require("detect.common").log_throttled
local is_hero = require("detect.common").is_hero
local who = require("detect.common").who
local mod_key = require("detect.common").mod_key

local DASH_SPELLS = require("detect.caster").DASH_SPELLS -- entries with a `dash_particle`
local match_text = require("detect.caster").match_text
local match_particle = require("detect.caster").match_particle
local resolve_owner = require("detect.caster").resolve_owner
local lacks_ability = require("detect.caster").lacks_ability
local known_caster = require("detect.caster").known_caster
local note_cast_particle = require("detect.caster").note_cast_particle
local modifier_group = require("detect.groups").modifier_group
local add_shot = require("detect.groups").add_shot
local note_echo = require("detect.track").note_echo
local cast_at_me = require("detect.casts").cast_at_me
local start_charge = require("detect.casts").start_charge
local quiet = require("detect.scan").quiet

local previews = {} -- hero handle -> his last "_preview" particle, which names the item he aims

-- small load-time subsets so hot particle and modifier callbacks don't scan all SPELLS
local TARGET_PARTICLES, RELEASE_PARTICLES, CHARGE_PARTICLES, MARK_SPELLS = {}, {}, {}, {}
for _, s in ipairs(SPELLS) do
  if s.target_particles then
    TARGET_PARTICLES[#TARGET_PARTICLES + 1] = s
  end

  if s.release_particle then
    RELEASE_PARTICLES[#RELEASE_PARTICLES + 1] = s
  end

  if s.charge_particle then
    CHARGE_PARTICLES[#CHARGE_PARTICLES + 1] = s
  end

  if s.mark_modifier and not s.modifier then
    MARK_SPELLS[#MARK_SPELLS + 1] = s
  end
end

-- the enabled entry whose `dash_particle` this is
local function dash_spell(low)
  for _, s in ipairs(DASH_SPELLS) do
    if enabled(s) and low:find(s.dash_particle, 1, true) then
      return s
    end
  end

  return nil
end

-- `dash_particle`: starts a dash's track the instant it begins, which a scan can step over; the
-- modifier poll then carries it. True when the particle was a dash's.
local function start_dash(low, owner)
  local s = dash_spell(low)
  if not s then
    return false
  end

  if not (valid(owner) and is_hero(owner)) or lacks_ability(owner, s) then
    return true
  end

  if s.echo and not note_echo(s, owner) then
    return true
  end

  modifier_group(S.groups, s, owner, S.now)
  -- read his abilities and start sampling now
  S.next_scan = 0
  if debugging() then
    log("%s started by its dash particle on %s", s.name, who(owner))
  end

  return true
end

-- `target_particles`: a tell made on its target (Soul Exchange's screen effect) means you are
-- the target, now
local function check_target_tells(name)
  for _, s in ipairs(TARGET_PARTICLES) do
    if enabled(s) and match_text(name, s.target_particles) then
      cast_at_me(s, U.short_name(name))
    end
  end
end

-- `release_particle`: the burst a wind-up ends in ends its charge, whatever clip played
local function end_charges(low, owner)
  for _, s in ipairs(RELEASE_PARTICLES) do
    if low:find(s.release_particle, 1, true) then
      local pawn = valid(owner) and owner or known_caster(s)
      local g = valid(pawn) and S.groups[mod_key(s, pawn)]
      if g and g.charge_until then
        g.strike_at = nil
        g.charge_until = nil
      end
    end
  end
end

-- the enabled entry whose `charge_particle` this is
local function charge_spell(low)
  for _, s in ipairs(CHARGE_PARTICLES) do
    if enabled(s) and low:find(s.charge_particle, 1, true) then
      return s
    end
  end

  return nil
end

-- `charge_particle`: a held dash's charge. True when the particle was one.
local function start_held_charge(low, owner)
  local s = charge_spell(low)
  if not s then
    return false
  end

  local pawn = owner or known_caster(s)
  if valid(pawn) and is_hero(pawn) and not lacks_ability(pawn, s) then
    start_charge(s, pawn)
  end

  return true
end

-- a tell still playing past its released index moves to a spare (negative) key, its group with it
local function move_playing_event(index)
  local old = S.events[index]
  if not (old and old.plays_on and not old.dead) then
    return
  end

  S.spare = (S.spare or 0) - 1
  local from = old.spell.id .. ":ev" .. index
  local to = old.spell.id .. ":ev" .. S.spare
  local moved = S.groups[from]
  if moved and moved.warning_ev == index then
    moved.warning_ev = S.spare
  end

  S.events[S.spare] = old
  S.groups[to] = moved
  S.groups[from] = nil
end

-- what a scan could miss, being over before the next one: a projectile, a modifier spell
-- starting, a cone's swing, a targeted tell, a carried ring
local function needs_scan_now(spell, low)
  if spell.modifier or spell.motion == "target" or spell.carried then
    return true
  end

  if spell.projectile and low:find(spell.projectile, 1, true) then
    return true
  end

  return spell.cone_particle and low:find(spell.cone_particle, 1, true)
end

-- a spell's particle: a new event, read by the next scan
local function open_event(d, ent, owner, low)
  local spell = match_particle(d.name)
  if not spell then
    return
  end

  move_playing_event(d.index)
  -- or the old particle's group hands on its start time
  S.groups[spell.id .. ":ev" .. d.index] = nil
  S.events[d.index] = {
    name = d.name,
    low = low,
    ent = ent,
    spell = spell,
    first = S.now,
    last = S.now,
    cps = {},
    owner = not spell.carried and owner or nil,
  }

  -- the walk always looks at this class from now on
  local cls = ent and try(ent, "get_class_name")
  if cls then
    quiet[cls] = false
  end

  if needs_scan_now(spell, low) then
    S.next_scan = 0
  end

  log_throttled("particle %s", U.short_name(d.name))
end

-- A particle was created: it may start a dash, a charge or a targeted cast at once, else it opens an event for the next scan.
local function track_particle(d)
  if not d or type(d.name) ~= "string" or d.index == nil then
    return
  end

  -- indexes are reused: the particle last at this index gets no more of its updates
  if S.events[d.index] then
    S.events[d.index].frozen = true
  end

  local ent = d.entity or d.entity_for_modifiers
  local owner = resolve_owner(ent)
  local low = d.name:lower()

  if d.name:find("_preview", 1, true) and valid(owner) then
    previews[handle(owner)] = { name = low, t = S.now }
  end

  if debugging() then
    debug_log.particle(d, owner)
  end

  note_cast_particle(low, owner)
  if start_dash(low, owner) then
    return
  end

  -- one made on a body is seen by everyone: on another hero, it is his
  if not valid(owner) or handle(owner) == handle(S.me) then
    check_target_tells(d.name)
  end

  end_charges(low, owner)
  if start_held_charge(low, owner) then
    return
  end

  open_event(d, ent, owner, low)
end

-- `path_cps` (Bishop Dash): a move whose particle names both ends of its path. Its lane is laid
-- as soon as both are known, its front leaving now at `speed`: it hits too soon for a scan.
local function lay_path_cps(r)
  local pc = r.spell.path_cps
  local a = pc and r.cps[pc[1]]
  local b = pc and r.cps[pc[2]]
  if not (a and b) or r.pathed then
    return
  end

  local owner = r.owner or known_caster(r.spell)
  if not owner or who(owner) ~= "an enemy" then
    return
  end

  r.pathed = true
  local length = dist(a.origin, b.origin)
  add_shot(r.spell, owner, b.origin, { a.origin, b.origin }, S.now + length / r.spell.speed, nil,
    S.rt)
  if debugging() then
    log("%s by %s: lane %.1f m", r.spell.name, who(owner), length / M)
  end
end

-- A particle moved: its control points, for the drawing and for `path_cps` lanes.
local function update_particle(d)
  if not d then
    return
  end

  -- a control point that follows an entity has no position of its own, and reads as the map's
  -- origin
  local pos = d.has_position ~= false and d.position
  debug_log.update_particle(d, pos)

  local r = S.events[d.index]
  if not r or r.frozen then
    return
  end

  r.last = S.now
  if not pos then
    return
  end

  -- a landing warning's first position is the game's own landing ring: draw it this frame
  local warning = r.spell.warning and r.low:find(r.spell.warning, 1, true)
  if next(r.cps) == nil and warning then
    S.next_scan = 0
  end

  if d.control_point == 0 and not r.from then
    r.from = pos
    r.from_t = S.now
  end

  r.cps[d.control_point] = { cp = d.control_point, origin = pos }
  lay_path_cps(r)
end

-- A particle ended, or the server let go of it.
local function destroy_particle(d)
  if not d then
    return
  end

  -- indexes are reused: a stale probe would measure a stranger
  debug_log.destroy_particle(d)

  local ev = S.events[d.index]
  if not ev or ev.frozen then
    return
  end

  -- A released index is not a destroyed particle: the server let go of it, the effect plays on
  -- (Radiant Daggers' tell is released as it is made). A ground tell with a fuse plays it out,
  -- and its fuse ends its drawing; any other release ends it now.
  local spell = ev.spell
  local timed = spell.duration or spell.duration_prop
  local tell = spell.warning and ev.low:find(spell.warning, 1, true)
  if d.released and timed and tell then
    ev.plays_on = true
  else
    ev.dead = S.now
  end

  if debugging() then
    debug_log.projectile_flight(ev)
  end
end

-- a modifier on you: Counterspell's block, or a spell's mark (`mark_modifier`)
local function modifier_on_me(mod)
  local name = tostring(try(mod, "get_name")):lower()

  -- Counterspell blocked a spell: its cooldown is timed from here if the item doesn't say
  if name:find("counterspell_watcher/modifier_active", 1, true) then
    S.counter_blocked = S.now
  end

  -- a mark with no caster modifier (Death Slam's lock-on) is its own tell
  for _, s in ipairs(MARK_SPELLS) do
    if enabled(s) and name:find(s.mark_modifier, 1, true) then
      cast_at_me(s, "its mark on you")
    end
  end
end

-- A modifier was added. The callback names the ability that made it, which catches hidden dash
-- modifiers the poll can miss (Leaping Slash's), and marks on you (`mark_modifier`).
local function track_modifier_add(mod, target)
  if not mod or not valid(target) or not is_hero(target) then
    return
  end

  local ab = try(mod, "get_ability")
  local abil = ab and try(ab, "get_name") or ""
  local mine = handle(target) == handle(S.me)

  if debugging() then
    debug_log.modifier_add(mod, target, abil, mine)
  end

  if mine then
    modifier_on_me(mod)
  end

  for _, s in ipairs(DASH_SPELLS) do
    if enabled(s) and abil:find(s.ability, 1, true) and not lacks_ability(target, s) then
      modifier_group(S.groups, s, target, S.now)
      S.next_scan = 0
      if debugging() then
        log("%s started by its modifier on %s", s.name, who(target))
      end

      return
    end
  end
end

return {
  track_particle = track_particle,
  update_particle = update_particle,
  destroy_particle = destroy_particle,
  track_modifier_add = track_modifier_add,
  previews = previews,
}
