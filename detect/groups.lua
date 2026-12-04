-- Groups: one per cast, holding what is known of it (its particles, owner, warning,
-- landing). Drawing and Evade read them from S.list.

local U = require("utils.all")
local P = require("detect.predict")

local CFG = U.CFG
local S = U.state
local valid = U.valid
local handle = U.handle
local dist = P.dist
local raise = P.raise
local trace_frac = P.trace_frac

local is_hero = require("detect.common").is_hero

local KEPT = { -- fields a group keeps when a scan rebuilds it
  "logged", "cone_at", "cone_seen", "dash_from", "at_me", "charge_until", "charge_at", "hit_in",
  "dive", "strike_at", "fires_at", "cast_from", "had_you", "wave", "in_sight", "in_view",
}

-- One group per cast instance (projectile, hero or loose particle), so simultaneous casts stay
-- apart. An instance keeps its first owner, so a later guess can't recolour it.
local function group_for(groups, spell, owner, inst)
  local key = spell.id .. ":" .. tostring(inst)
  if groups[key] then
    return groups[key]
  end

  local old = S.groups[key]
  local g = {
    spell = spell,
    owner = old and valid(old.owner) and old.owner or owner,
    first = old and old.first or S.now,
    particles = {},
    seen = {},
  }
  if old then
    for _, k in ipairs(KEPT) do
      g[k] = old[k]
    end

    if old.last and old.last > S.now then
      g.last = old.last
    end
  end

  groups[key] = g
  return g
end

-- The group of a spell whose projectile is the hero himself (a dash, leap or wind-up). Its dash
-- particle, the per-frame poll and the scan all renew the same key. `casting`: seen in its cast
-- delay, so a `windup` fires that long after it was first seen; seen already under way, it has
-- fired.
local function modifier_group(groups, spell, pawn, now, casting)
  local g = group_for(groups, spell, pawn, "mod" .. tostring(handle(pawn)))
  g.caster = pawn
  g.landing_ent = pawn
  g.mod = true
  g.mod_at = now
  g.last = now

  if spell.windup and not g.fires_at then
    g.fires_at = casting and g.first + spell.windup or now
  end

  return g
end

-- a group for a cast seen once (a bullet, a clip): kept until its `last`, then CLEAR_DELAY
local function add_group(g)
  S.shot_n = S.shot_n + 1
  S.groups["shot" .. S.shot_n] = g
  S.list = S.groups
  return g
end

-- a group for a bullet or a laid lane; its shooter is noted in `bullet_owners`
local function add_shot(spell, owner, land, path, last, lands_at, rt0)
  spell.bullet_owners = spell.bullet_owners or {}
  spell.bullet_owners[handle(owner)] = true

  return add_group({
    spell = spell,
    owner = owner,
    first = S.now,
    last = last,
    logged = true,
    particles = {},
    seen = {},
    land = land,
    path = path,
    shot = true,
    lands_at = lands_at,
    rt0 = rt0,
  })
end

-- the key of a group's motion samples
local function proj_key(g)
  -- a hero followed by a modifier gets a sample per spell, or one spell's `min_speed` wiped
  -- another's lane
  if g.landing_ent and g.mod then
    return g.spell.id .. ":" .. tostring(handle(g.landing_ent))
  end

  if g.landing_ent then
    return handle(g.landing_ent)
  end

  return g.landing_ev and ("ev" .. g.landing_ev)
end

-- adds a particle's control points to `g`, each spot once
local function add_particle(g, name, cps)
  local out = {}
  for _, cp in ipairs(cps or {}) do
    local o = cp.origin
    local key = U.fmt("%s:%.0f:%.0f:%.0f", tostring(name), o.x, o.y, o.z)
    if not g.seen[key] then
      g.seen[key] = true
      table.insert(out, cp)
    end
  end

  if #out > 0 then
    table.insert(g.particles, { name = name, control_points = out })
  end
end

-- the control point numbered `n` (a point without a number is numbered by its position)
local function control_point(cps, n)
  local found
  for i, c in ipairs(cps or {}) do
    if (c.cp or i - 1) == n then
      found = c
    end
  end

  return found
end

-- the floor under `p`: a tell's CP0 can float (Disengaging Sigil's is at Apollo's waist), and
-- the ability itself traces down 1000 u for its area
local function ground_below(p, ignore)
  local top = raise(p, 10)
  local ok, frac = pcall(trace_frac, top, raise(p, -1000), ignore)
  if not ok or not frac or frac >= 1 then
    return p
  end

  return Vector(p.x, p.y, top.z - 1010 * frac)
end

-- where a tell's area lies: its first control point (or `warning_cp`), on the floor
local function note_warning(g, cps, spell)
  local cp
  if spell.warning_cp then
    -- the area is on another control point (Captivating Read's CP1)
    cp = control_point(cps, spell.warning_cp)
  else
    cp = cps and cps[1]
  end

  if cp then
    g.warning = ground_below(cp.origin, g.owner)
  end
end

-- takes in one of a group's particles: the entity it follows, its warning spot, its size
local function note_particle(g, e, name, cps, spell)
  add_particle(g, name, cps)
  local low = (name or ""):lower()

  -- a `carried` ring (Sticky Bomb) follows whoever its particle is on
  if spell.carried and valid(e) then
    g.caster = e
    g.mod_at = S.now
  end

  local is_proj = spell.projectile and low:find(spell.projectile, 1, true)
  if is_proj and not g.landing_ent and valid(e) and (spell.follow_caster or not is_hero(e)) then
    g.landing_ent = e
  end

  if spell.warning and low:find(spell.warning, 1, true) and not g.warning then
    note_warning(g, cps, spell)
  end

  -- `radius_cp`: the tell sizes its area by that point's x, if it is a sane 50-2000 u
  local c = spell.radius_cp and control_point(cps, spell.radius_cp)
  local x = c and c.origin and c.origin.x
  if x and x > 50 and x < 2000 then
    g.cp_radius = x
  end
end

-- A cone's swing particle (`cone_particle`) starts its fan on `hero`. A burst's first sighting
-- sets the clock (`at`: the particle's creation time, if known), so later sightings don't push
-- it back; a gap, or a particle created a scan later, is a new swing.
local function note_cone(g, hero, now, at)
  local gap = now - (g.cone_seen or 0) > CFG.SCAN_EVERY * 1.5
  local newer = g.cone_at and at and at > g.cone_at + CFG.SCAN_EVERY
  if not g.cone_at or gap or newer then
    g.cone_at = at or now
  end

  g.cone_seen = now
  g.caster = hero
end

-- the projectile group of `g`'s spell whose landing is nearest `g`'s warning (or, without a
-- warning, any of the same owner's)
local function nearest_projectile(groups, g)
  local best
  local best_d

  for _, o in pairs(groups) do
    local tracked = (o.landing_ent or o.landing_ev) and o.spell == g.spell
    -- a warning matches by spot alone: its owner is often a guess
    local matches = g.warning or handle(o.owner) == handle(g.owner)
    if tracked and matches then
      local d = 0
      if g.warning then
        d = o.land and dist(g.warning, o.land) or math.huge
      end

      if d < CFG.MERGE_DIST and (not best_d or d < best_d) then
        best = o
        best_d = d
      end
    end
  end

  return best
end

-- Hero groups and loose warnings of a spell that also has a tracked projectile are folded into
-- that projectile, so one bomb draws once.
local function fold_into_projectiles(groups)
  for key, g in pairs(groups) do
    local loose = not (g.landing_ent or g.landing_ev or g.shot)
    local best = loose and nearest_projectile(groups, g)
    if best then
      best.warning = best.warning or g.warning
      best.caster = best.caster or g.caster
      for _, p in ipairs(g.particles) do
        add_particle(best, p.name, p.control_points)
      end

      groups[key] = nil -- clearing a key during pairs is allowed
    end
  end
end

return {
  group_for = group_for,
  modifier_group = modifier_group,
  add_group = add_group,
  add_shot = add_shot,
  proj_key = proj_key,
  note_particle = note_particle,
  note_cone = note_cone,
  fold_into_projectiles = fold_into_projectiles,
}
