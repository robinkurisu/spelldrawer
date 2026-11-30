-- Starting a cast from a tell that comes before the spell itself: a clip, a sound or a mark
-- on you. Thrown, lobbed and wall casts get a group of their own; targeted ones start on
-- their caster.

local U = require("spelldrawer_util")
local P = require("detect.predict")
local debug_log = require("detect.debuglog")

local CFG = U.CFG
local S = U.state
local try = U.try
local handle = U.handle
local log = U.log
local sqrt = math.sqrt
local M = CFG.UNITS_PER_M
local dist = P.dist
local lerp = P.lerp
local raise = P.raise
local along = P.along
local trace_frac = P.trace_frac

local debugging = require("detect.common").debugging
local who = require("detect.common").who
local known_caster = require("detect.caster").known_caster
local group_for = require("detect.groups").group_for
local modifier_group = require("detect.groups").modifier_group
local add_group = require("detect.groups").add_group
local aim_throw = require("detect.track").aim_throw

local BODY_Z = CFG.BODY_Z
local LOB_AGAIN = 0.5 -- s: one throw plays its clip up to 3 times in 0.3 s

-- an item's mark names which item his clips were: another item's guess from them (`cast_anim`)
-- is dropped
local function drop_other_item_guesses(s)
  for k, g in pairs(S.groups) do
    local guess = g.spell.cast_anim and g.cast_from and math.abs(S.now - g.first) < 0.3
    if g.spell ~= s and guess then
      S.groups[k] = nil -- clearing a key during pairs is allowed
      if debugging() then
        log("%s dropped: that cast was %s", g.spell.name, s.name)
      end
    end
  end
end

-- A targeted spell is on you now (`why`): its group starts on its caster, timed from this moment.
local function cast_at_me(s, why)
  S.targeted[s.id] = S.now
  if s.item then
    drop_other_item_guesses(s)
  end

  local caster = known_caster(s)
  if caster then
    local g = group_for(S.groups, s, caster, handle(caster))
    -- nothing else refreshes it: kept until its hit, including its flight to you (`speed`)
    local a = try(caster, "get_origin")
    local b = try(S.me, "get_origin")
    local fly = s.speed and a and b and dist(a, b, true) / s.speed or 0

    -- a mark after the last one's hit, or after it was cleansed (`not g.at_me`), is a new cast
    if not g.at_me or S.now > g.first + (s.hit_delay or 0) + fly then
      g.first = S.now
    end

    g.caster = caster
    g.at_me = true
    g.last = S.now + (s.hit_delay or 0) + fly
    S.list = S.groups
  end

  if debugging() then
    log("%s is aimed at you (%s), cast by %s", s.name, why,
      caster and who(caster) or "no one known")
    -- what enemies showed just before: an earlier tell, if any
    debug_log.open_probe(caster, s.name)
  end
end

-- A held or wound-up dash begins (`charge_particle`, `charge_anim`): his lane along his aim
-- until he lunges, for `charge_max` at most. `hit`: seconds from the clip to the hit, if the
-- clip says.
local function start_charge(s, pawn, hit)
  local g = modifier_group(S.groups, s, pawn, S.now)
  g.charge_at = S.now
  g.charge_until = S.now + s.charge_max
  g.strike_at = nil
  g.dive = nil

  -- `dive_speed`: the fan lies where he lands, hitting once he gets there (re-aimed by
  -- hold_charge)
  local land, yaw, length
  if s.dive_speed and hit then
    land, yaw, length = P.dive_land(pawn, s)
  end

  if land then
    hit = hit + length / s.dive_speed
    g.dive = { o = land, yaw = yaw, at = S.now + hit }
    -- from high up, past `charge_max`
    g.charge_until = math.max(g.charge_until, S.now + hit)
  end

  g.hit_in = hit
  if s.windup then
    g.fires_at = S.now + s.windup
  end

  S.next_scan = 0
  S.list = S.groups

  if debugging() then
    -- a lane that misses you while its shot hits you shows here as an aim far off you
    local _, src = U.aim_dir(pawn)
    log("%s charging on %s, aimed by %s, %s deg off you", s.name, who(pawn), tostring(src),
      debug_log.aim_off_you(pawn))
  end
end

-- `throw_anim`: a shot the client sees too late (Lightning Ball's) is thrown from its clip
-- instead, leaving `throw_delay` after it
local function throw_shot(s, ent)
  local g = {
    spell = s,
    owner = ent,
    thrower = ent,
    first = S.now,
    logged = true,
    particles = {},
    seen = {},
    shot = true,
    rt0 = S.rt + s.throw_delay,
  }
  if not aim_throw(g) then
    return
  end

  add_group(g)
  s.throws = s.throws or {}
  s.throws[handle(ent)] = g

  if debugging() then
    log("%s thrown by %s: lane %.1f m", s.name, who(ent), dist(g.land, g.path[1]) / M)
  end
end

-- A cast told by its caster's clips or `cast_sound`: a thrown lane (`throw_anim`), else a
-- targeted spell started on him. `cast_at` keeps when, so one cast both tell of starts once.
local function cast_shot(s, ent, why)
  s.cast_at = s.cast_at or {}
  s.cast_at[handle(ent)] = S.now
  if s.throw_anim then
    return throw_shot(s, ent)
  end

  local g = group_for(S.groups, s, ent, handle(ent))
  local range = U.ability_value(ent, s, s.range_prop, s.range or 10)
  g.caster = ent
  g.first = S.now
  g.at_me = nil
  g.cast_from = try(ent, "get_origin")
  -- nothing else refreshes it
  g.last = S.now + (s.hit_delay or 0) + range / s.speed + 0.5
  S.list = S.groups

  if debugging() then
    log("%s cast by %s, from his %s", s.name, who(ent), why)
  end
end

-- whether `ent` lobbed `s` within LOB_AGAIN: one throw, one arc
local function lobbed_lately(s, ent)
  for _, g in pairs(S.groups) do
    if g.lob and g.spell == s and g.owner == ent and S.now - g.first < LOB_AGAIN then
      return true
    end
  end

  return false
end

-- `lob_anim`: a grenade faster than a scan (Consecrating Grenade) is lobbed from his throw clip,
-- from his chest along his aim at `lob_speed`, `lob_up` more up, until the grenade itself takes
-- over.
local function lob_shot(s, ent)
  if lobbed_lately(s, ent) then
    return
  end

  local o = try(ent, "get_origin")
  local f = U.aim_dir(ent)
  if not (o and f) then
    return
  end

  local v = Vector(f.x * s.lob_speed, f.y * s.lob_speed, f.z * s.lob_speed + (s.lob_up or 0))
  local ok, land, path = pcall(P.predict_arc, raise(o, BODY_Z), v, s, ent)
  if not (ok and land) then
    return
  end

  local touch = S.now + (#path - 1) * CFG.ARC_DT
  if s.bounce then
    land, path = P.bounce_on(path, v, touch - S.now + s.arm, s, ent)
  end

  local g = add_group({
    spell = s,
    owner = ent,
    first = S.now,
    last = S.now + (#path - 1) * CFG.ARC_DT,
    logged = true,
    particles = {},
    seen = {},
    land = land,
    path = path,
    shot = true,
    lands_at = touch,
    lob = true,
  })
  s.throws = s.throws or {}
  s.throws[handle(ent)] = g

  if debugging() then
    log("%s lobbed by %s: blows %.1f m off in %.2f s", s.name, who(ent),
      dist(land, o, true) / M, g.last - S.now)
  end
end

-- `wall_anim` (Grasping Hands): a wall whose spots come too late to walk off is laid from her
-- cast clip, `wall_length` across her aim where it meets the floor (or `range` out at her feet),
-- as hand spots 1 m apart. draw_wall drops them once the real ones are seen.
-- shortcut: a floor beyond her aim's reach is taken at the height of her feet; trace down if
-- walls laid off a ledge are drawn in the air
local function aim_wall(s, ent)
  local o = try(ent, "get_origin")
  local f = U.aim_dir(ent)
  local flat = f and sqrt(f.x * f.x + f.y * f.y)
  if not (o and flat and flat > 1e-3) then
    return
  end

  local range = U.ability_value(ent, s, s.range_prop, s.range)
  local eye = raise(o, CFG.HEAD)
  local to = along(eye, f, range)
  local frac = trace_frac(eye, to, ent)
  local c
  if frac and frac < 1 then
    c = lerp(eye, to, frac)
  else
    c = Vector(o.x + f.x / flat * range, o.y + f.y / flat * range, o.z)
  end

  local length = U.ability_value(ent, s, s.wall_length_prop, s.wall_length)
  local ux, uy = -f.y / flat, f.x / flat
  local n = math.max(2, math.floor(length / M))
  local cps = {}
  for i = 0, n do
    local k = (i / n - 0.5) * length
    table.insert(cps, { origin = Vector(c.x + ux * k, c.y + uy * k, c.z) })
  end

  add_group({
    spell = s,
    owner = ent,
    first = S.now,
    last = S.now + s.wall_delay,
    logged = true,
    seen = {},
    shot = true,
    aimed = true,
    wall_mid = c,
    particles = { { control_points = cps } },
  })

  if debugging() then
    log("%s cast by %s: wall %.1f m long laid %.1f m off her, from her %s clip", s.name, who(ent),
      length / M, dist(c, o, true) / M, s.wall_anim)
  end
end

return {
  cast_at_me = cast_at_me,
  start_charge = start_charge,
  throw_shot = throw_shot,
  cast_shot = cast_shot,
  lob_shot = lob_shot,
  aim_wall = aim_wall,
}
