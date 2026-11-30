-- The periodic scan: rebuilds the groups from the heroes, the entities that carry a spell
-- (found by a walk over the map, a share per frame) and the particle events.

local U = require("spelldrawer_util")
local ui = require("spelldrawer_menu").ui
local P = require("detect.predict")

local CFG = U.CFG
local S = U.state
local try = U.try
local valid = U.valid
local handle = U.handle
local log = U.log
local M = CFG.UNITS_PER_M
local dist2 = P.dist2

local debugging = require("detect.common").debugging
local log_throttled = require("detect.common").log_throttled
local is_hero = require("detect.common").is_hero
local who = require("detect.common").who
local active_spells = require("detect.caster").active_spells
local match_text = require("detect.caster").match_text
local match_particle = require("detect.caster").match_particle
local match_class = require("detect.caster").match_class
local class_named = require("detect.caster").class_named
local casting_spell = require("detect.caster").casting_spell
local in_cast = require("detect.caster").in_cast
local resolve_owner = require("detect.caster").resolve_owner
local pawn_id = require("detect.caster").pawn_id
local lacks_ability = require("detect.caster").lacks_ability
local note_holders = require("detect.caster").note_holders
local known_caster = require("detect.caster").known_caster
local cast_of = require("detect.caster").cast_of
local group_for = require("detect.groups").group_for
local modifier_group = require("detect.groups").modifier_group
local proj_key = require("detect.groups").proj_key
local note_particle = require("detect.groups").note_particle
local note_cone = require("detect.groups").note_cone
local fold_into_projectiles = require("detect.groups").fold_into_projectiles
local samples = require("detect.track").samples
local is_on = require("detect.modifiers").is_on
local modifier_started = require("detect.modifiers").modifier_started
local modifier_spells = require("detect.modifiers").modifier_spells
local modifier_pawns = require("detect.modifiers").modifier_pawns
local same_poll = require("detect.modifiers").same_poll

local PAWN = "C_CitadelPlayerPawn"

local carriers = {} -- handle -> a non-hero entity the walk found carrying a spell
local quiet = {} -- class -> walk looks in a row that found nothing; false: never skipped
local walk = { i = 1, n = 0, per = 0, round = 0, seen = {} } -- the walk over every entity, a share per frame (see walk_step)
local scan_ctx -- the last scan's active spells and range, for the walk; nil until a scan ran
local pawns_by -- how heroes were last found, logged when it changes

-- every hero on the map: by class name, else picked out of every entity
local function hero_pawns()
  local ok, list = pcall(entity_list.by_class_name, PAWN)
  local by = ok and type(list) == "table" and #list > 0
  if by ~= pawns_by then
    pawns_by = by
    log("heroes: %s", by and "found by class name" or ("by_class_name gave none ("
      .. tostring(list) .. "), picked out of every entity"))
  end

  if by then
    return list
  end

  local oka, all = pcall(entity_list.get_all)
  list = {}
  for _, e in ipairs(oka and type(all) == "table" and all or {}) do
    if is_hero(e) then
      table.insert(list, e)
    end
  end

  return list
end

-- whether `e` is within sqrt(`far2`) of you at `me_o` (no `me_o`: no limit)
local function in_range(e, me_o, far2)
  local o = try(e, "get_origin")
  if not (o and me_o) then
    return true
  end

  return dist2(o, me_o) <= far2
end

-- The spell `e`'s particles show, and those of its particles that are that spell's. Ground
-- tells and `carried` rings are skipped: they are drawn from their own particle events, one per
-- cast (on a hero a tell is only his aim preview).
local function particle_spell(e, particles, is_pawn, active)
  local spell
  local matched = {}

  for _, p in ipairs(particles) do
    local s = match_particle(p.name, active)
    local tell = s and s.warning and match_text(p.name, { s.warning })
    -- a hero can carry another's on-hit effect beside his own cast: the first spell's only
    local own = s and not tell and not s.carried and not (is_pawn and lacks_ability(e, s))
    if own then
      spell = spell or s
      if s == spell then
        table.insert(matched, p)
      end
    end
  end

  return spell, matched
end

-- The spell entity `e` (class `cls`) carries, by particle, class or (a hero) his cast; the
-- particles of that spell; and how many particles it has.
local function entity_spell(e, cls, active, spells)
  local is_pawn = cls == PAWN
  local ok, particles = pcall(U.call, e, "get_particles")
  if not ok or type(particles) ~= "table" then
    particles = nil
  end

  local spell, matched = particle_spell(e, particles or {}, is_pawn, active)
  if not spell then
    spell = match_class(e, cls, active)
  end

  if not spell and is_pawn then
    spell = casting_spell(e, spells)
  end

  if spell and is_pawn and lacks_ability(e, spell) then
    spell = nil
  end

  return spell, matched, particles and #particles or 0
end

-- lists every entity for a new walk round; false when the list doesn't read
local function start_walk_round()
  local t0 = S.prof_add and U.clock()
  local ok, all = pcall(entity_list.get_all)
  if t0 then
    S.prof_add("scan: walk list", U.clock() - t0)
  end

  if not ok or type(all) ~= "table" then
    walk.all = nil
    return false
  end

  walk.all = all
  walk.i = 1
  walk.n = #all
  walk.per = math.ceil(walk.n / CFG.WALK_FRAMES)
  walk.probe = walk.round % CFG.WALK_PROBE == 0
  walk.round = walk.round + 1
  return true
end

-- one walk look at `e`; true when it is a carrier not known yet
local function walk_look(e, me_o)
  -- the list is a round old: the entity may be gone
  local cls = valid(e) and try(e, "get_class_name")
  if not cls or cls == PAWN then
    return false
  end

  local q = quiet[cls]
  if q == nil then
    q = not class_named(cls) and 0
    quiet[cls] = q
  end

  local skipped = q and q >= CFG.WALK_QUIET and not walk.probe
  if skipped or not in_range(e, me_o, scan_ctx.far2) then
    return false
  end

  local spell, _, n = entity_spell(e, cls, scan_ctx.active, scan_ctx.spells)
  if spell or n > 0 then
    quiet[cls] = false
  elseif q then
    quiet[cls] = q + 1
  end

  local h = spell and handle(e)
  if not h then
    return false
  end

  local new = not carriers[h]
  carriers[h] = e
  walk.seen[h] = true
  return new
end

-- One frame's share of the walk over every entity, finding the non-heroes that carry a spell (a
-- bomb, a trap, the world with its tells) into `carriers`. All in one scan was a 20 ms frame. A
-- class that found nothing CFG.WALK_QUIET times in a row is only looked at every
-- CFG.WALK_PROBE-th round, as each look allocates. Returns true when it found a new carrier.
-- shortcut: a carrier with no particle event (known by class, or there before the script) is
-- found up to a round late (~0.2 s); lower WALK_FRAMES or WALK_PROBE if one draws late
local function walk_step()
  if not scan_ctx then
    return false
  end

  if (not walk.all or walk.i > walk.n) and not start_walk_round() then
    return false
  end

  local me_o = scan_ctx.md > 0 and S.me and try(S.me, "get_origin")
  local found = false
  for i = walk.i, math.min(walk.n, walk.i + walk.per - 1) do
    if walk_look(walk.all[i], me_o) then
      found = true
    end
  end

  walk.i = walk.i + walk.per

  -- round over: drop the carriers it didn't come by
  if walk.i > walk.n then
    for h in pairs(carriers) do
      if not walk.seen[h] then
        carriers[h] = nil
      end
    end

    walk.seen = {}
  end

  return found
end

-- Profile: adds the time since `t0` under `name`; returns the clock now (nil with Profile off)
local function lap(name, t0)
  if not t0 then
    return nil
  end

  local t = U.clock()
  S.prof_add(name, t - t0)
  return t
end

-- an instant melee cone has only its swing particle to go by
local function note_cone_particles(g, e, spell, matched)
  for _, p in ipairs(matched) do
    if match_text(p.name, { spell.cone_particle }) then
      note_cone(g, e, S.now)
      return
    end
  end
end

-- puts entity `e`'s spell into its group: owner, particles, followed entity, cone
local function group_entity(groups, e, cls, spell, matched)
  local is_pawn = cls == PAWN
  local owner = not spell.carried and resolve_owner(e) or known_caster(spell)
  if not owner then
    return
  end

  local g = group_for(groups, spell, owner, handle(e))
  if is_pawn then
    g.caster = g.caster or e
  end

  if #matched > 0 then
    if not g.ent and not is_pawn then
      g.ent = e
    end

    for _, p in ipairs(matched) do
      note_particle(g, e, p.name, p.control_points, spell)
    end
  end

  -- a line shot known by its class alone (Rook Battery's rook) is what its lane follows; a
  -- projectile class only, as an ability's own entity sits on its hero
  if not is_pawn and #matched == 0 and not g.landing_ent and spell.motion == "line" then
    local vdata = try(e, "get_vdata_class_name") or ""
    if (cls .. vdata):lower():find("projectile", 1, true) then
      g.landing_ent = e
    end
  end

  if is_pawn and spell.cone_particle then
    note_cone_particles(g, e, spell, matched)
  end

  if not g.logged then
    g.logged = true
    if debugging() then
      log("detected %s on %s", spell.name, cls)
    end
  end
end

-- while a spell's modifier is on hero `e` (or he winds up an `aim` or `windup` spell), he is
-- its projectile
local function read_hero_modifier(groups, e, s, id)
  -- another hero's spell isn't looked up on him; a `carried` one is worn off someone's cast
  local his = s.carried or not (id > 0 and s.hero_id and id ~= s.hero_id)
  if not his then
    return
  end

  local casting = (s.aim or s.windup) and in_cast(e, s)
  if not (is_on(handle(e), s) or casting) then
    return
  end

  if not s.carried and lacks_ability(e, s) then
    return
  end

  local g = modifier_group(groups, s, e, S.now, casting)
  if s.carried then
    g.owner = known_caster(s) or g.owner -- her ability sizes it
  end

  if not g.logged and debugging() then
    g.logged = true
    log("%s %s on %s", s.name, (s.aim or s.windup) and "wind-up" or "modifier", who(e))
  end
end

-- one entity's spell and groups; whether it is in range and carries a spell
local function read_entity(groups, e, cls, me_o)
  local is_pawn = cls == PAWN
  local near = in_range(e, me_o, scan_ctx.far2)
  if is_pawn then
    S.near[handle(e)] = near
  end

  if not near then
    return false
  end

  local spell, matched = entity_spell(e, cls, scan_ctx.active, scan_ctx.spells)
  -- a wall's hands are each drawn from their own event, timed
  if spell and spell.motion ~= "wall" then
    group_entity(groups, e, cls, spell, matched)
  end

  if is_pawn then
    local id = pawn_id(e)
    for _, s in ipairs(scan_ctx.spells) do
      read_hero_modifier(groups, e, s, id)
    end
  end

  return spell ~= nil
end

-- who cast event `ev`'s spell, or nil
local function event_owner(idx, ev)
  local spell = ev.spell

  -- a `carried` ring's particle sits on its carrier: the cast it came with names its caster
  if spell.carried and ev.cast_by == nil then
    ev.cast_by = cast_of(ev)
    if ev.cast_by == false and debugging() then
      log("event %d: %s is yours or an ally's, not drawn", idx, spell.name)
    end
  end

  local owner = ev.owner or ev.cast_by or not spell.carried and resolve_owner(ev.ent) or nil
  if owner or ev.cast_by == false then
    return owner
  end

  owner = known_caster(spell)
  ev.owner = owner
  -- allies' are not logged, here or in group_event: they flooded the log
  if owner and debugging() and who(owner) ~= "an ally" then
    log("event %d owner by hero: %s", idx, who(owner))
  end

  return owner
end

-- puts particle event `ev` into its group; tells and wall hands get an instance of their own
local function group_event(groups, idx, ev, owner, cps)
  local spell = ev.spell
  local low = ev.name:lower()

  -- a ground tell and a wall's hand are instances of their own: grouped by entity, every cast
  -- shared the first one's start time
  local tell = spell.warning and low:find(spell.warning, 1, true)
  local own = tell or not valid(ev.ent) or spell.motion == "wall"
  local g = group_for(groups, spell, owner, own and ("ev" .. idx) or handle(ev.ent))
  local is_proj = spell.projectile and low:find(spell.projectile, 1, true)

  -- a group starts with its newest live projectile particle, or a quick recast starts past its
  -- fuse
  if is_proj and not ev.dead and ev.first > (g.started or -math.huge) then
    g.started = ev.first
    g.first = ev.first
  end

  -- a wall's duration and a carried ring's fuse count from the particle, not the later scan
  if (spell.motion == "wall" or spell.carried) and ev.first < g.first then
    g.first = ev.first
  end

  if #cps > 0 and not g.ent and valid(ev.ent) then
    g.ent = ev.ent
  end

  -- a dead particle has nothing to follow
  note_particle(g, not ev.dead and ev.ent or nil, ev.name, cps, spell)
  if tell then
    g.warning_ev = idx -- the area is drawn while its tell lives
  end

  -- a cone's swing particle starts the fan on its hero, whichever entity it was reported on
  local swing = spell.cone_particle and low:find(spell.cone_particle, 1, true)
  if swing and valid(owner) and is_hero(owner) then
    note_cone(g, owner, S.now, ev.first)
  end

  -- a projectile particle with no projectile entity is followed itself, unless it sits on a gone
  -- entity or a hero (`follow_caster` aside)
  local on = ev.ent ~= nil and (not valid(ev.ent) or not spell.follow_caster and is_hero(ev.ent))
  if is_proj and not g.landing_ent and not g.landing_ev and not on then
    g.landing_ev = idx
  end

  if not ev.merged then
    ev.merged = true
    if debugging() and not (valid(owner) and who(owner) == "an ally") then
      log("event %d merged: %s", idx, spell.name)
    end
  end
end

-- one particle event, into its caster's group; not an on-hit effect, nor one with no owner
local function read_event(groups, idx, ev)
  local cps = {}
  for _, cp in pairs(ev.cps) do
    table.insert(cps, cp)
  end

  table.sort(cps, function(a, b) return a.cp < b.cp end) -- CP0 first

  local owner = event_owner(idx, ev)

  -- an on-hit effect on a victim, or a carried ring of yours or an ally's: not drawn
  if ev.cast_by == false then
    return
  end

  local spell = ev.spell
  if valid(ev.ent) and is_hero(ev.ent) and not spell.carried and lacks_ability(ev.ent, spell) then
    return
  end

  if not owner then
    if debugging() then
      log("event %d has no owner: on %s, valid %s", idx, tostring(try(ev.ent, "get_class_name")),
        tostring(valid(ev.ent)))
    end

    return
  end

  group_event(groups, idx, ev, owner, cps)
end

-- S.pawns: every hero on the map, and which spells each holds
local function scan_heroes(spells)
  for _, e in ipairs(hero_pawns()) do
    if valid(e) then
      note_holders(e, spells)
      table.insert(S.pawns, e)
    end
  end
end

-- reads every hero and every carrier the walk found; drops carriers that carry nothing now
local function scan_entities(groups, me_o)
  for _, e in ipairs(S.pawns) do
    read_entity(groups, e, PAWN, me_o)
  end

  for h, e in pairs(carriers) do
    local cls = valid(e) and try(e, "get_class_name")
    local carries = cls and cls ~= PAWN and read_entity(groups, e, cls, me_o)
    if not carries then
      carriers[h] = nil -- clearing a key during pairs is allowed
    end
  end
end

-- reads every particle event, dropping stale ones and those of spells turned off
local function scan_events(groups, active)
  for idx, ev in pairs(S.events) do
    local stale = S.now - (ev.last or ev.first) > 15
    local long_dead = ev.dead and S.now - ev.dead > 1
    if stale or long_dead or not active[ev.spell] then
      S.events[idx] = nil
    else
      read_event(groups, idx, ev)
    end
  end
end

-- this scan's groups are stamped seen; last scan's groups not seen are kept until CLEAR_DELAY
-- after they were last seen
local function keep_recent_groups(groups)
  for _, g in pairs(groups) do
    g.last = S.now
  end

  for key, g in pairs(S.groups) do
    if not groups[key] and S.now - (g.last or g.first) < CFG.CLEAR_DELAY then
      groups[key] = g
    end
  end
end

-- Every CFG.SCAN_EVERY (or at once when a modifier spell starts, or S.next_scan is zeroed):
-- rebuilds S.list from the heroes, the carriers the walk found and the particle events. Between
-- scans it only takes the walk's next step.
local function scan()
  local t = S.prof_add and U.clock()
  local started = modifier_started()
  t = lap("scan: modifier read", t)

  if S.now < S.next_scan and not started then
    if walk_step() then
      S.next_scan = 0 -- a new carrier: read and drawn next frame
    end

    lap("scan: walk", t)
    return
  end

  S.next_scan = S.now + CFG.SCAN_EVERY

  local spells = active_spells()
  -- what modifier_started just read
  local old_pawns = S.mod_pawns
  local old_spells = S.mod_spells

  S.pawn_ids = {}
  S.mod_spells = modifier_spells(spells)
  S.holders = {}
  S.pawns = {}
  S.mod_pawns = nil
  S.near = {} -- hero handle -> in range, for the per-frame modifier poll

  local groups = {}
  if #spells == 0 then
    log_throttled("scan skipped: every ability is toggled off in the hero menus")
    S.list = groups
    scan_ctx = nil
    return
  end

  local md = ui.sp_dist:Get() or 0
  local active = {}
  for _, s in ipairs(spells) do
    active[s] = true
  end

  scan_ctx = { active = active, spells = spells, md = md, far2 = ((md + 20) * M) ^ 2 }

  -- heroes first: known_caster reads them, and an ownerless carrier can come before them
  scan_heroes(spells)
  S.mod_pawns = modifier_pawns()
  if not same_poll(old_pawns, old_spells) then
    modifier_started()
  end

  t = lap("scan: heroes", t)

  walk_step()
  t = lap("scan: walk", t)

  local me_o = md > 0 and S.me and try(S.me, "get_origin")
  scan_entities(groups, me_o)
  t = lap("scan: entities", t)

  scan_events(groups, active)
  keep_recent_groups(groups)

  -- the latest prediction, which folding matches warnings by
  for _, g in pairs(groups) do
    local s = samples[proj_key(g) or false]
    if s then
      g.land, g.path = s.land, s.path
    end
  end

  fold_into_projectiles(groups)

  S.groups = groups
  S.list = groups
  lap("scan: events and groups", t)
end

return {
  scan = scan,
  quiet = quiet,
}
