-- Cast, bullet, animation clip and sound callbacks: early tells that come before a spell's
-- projectile or modifier (bullets, throws, lobs, charges, walls, melee, item aims, guardians).

local U = require("utils.all")
local SPELLS = require("spells.all")
local debugging = require("menu.controls").debugging
local P = require("detect.predict")
local C = require("detect.caster")
local G = require("detect.groups")
local debug_log = require("detect.debuglog")

local CFG = U.CFG
local S = U.state
local try = U.try
local field = U.field
local valid = U.valid
local handle = U.handle
local log = U.log
local sqrt = math.sqrt
local M = CFG.UNITS_PER_M
local dist = P.dist
local lerp = P.lerp
local raise = P.raise
local along = P.along
local trace_frac = P.trace_frac

local enabled, is_hero, is_enemy, who = C.enabled, C.is_hero, C.is_enemy, C.who
local resolve_owner, lacks_ability, known_caster = C.resolve_owner, C.lacks_ability, C.known_caster
local CAST_SOUNDS = C.CAST_SOUNDS
local mod_key, group_for, modifier_group = G.mod_key, G.group_for, G.modifier_group
local add_group, add_shot = G.add_group, G.add_shot
local aim_throw = require("detect.track").aim_throw

local BODY_Z = CFG.BODY_Z
local LOB_AGAIN = 0.5 -- s: one throw plays its clip up to 3 times in 0.3 s
local BULLET_LAG = 0.04 -- s: a bullet event comes this long after it left
local SINGLE_YAW = { 0 }
local GUARDIAN = "C_NPC_TrooperBoss"
local GUARD_HIT = { -- s from a guardian's melee sound to its hit. shortcut: Tier 1 timings, used for every tier; measure the others in Debug Mode
  ["Melee.Swing"] = 0.43,
  ["Melee.Slam"] = 0.52,
}

local previews = {} -- hero handle -> his last "_preview" particle, which names the item he aims
local bullet_matches = {} -- weapon name -> the entries its bullets can be, worked out once

-- records a hero's last "_preview" particle (called from detect/particles.lua)
local function note_preview(owner, low)
  previews[handle(owner)] = { name = low, t = S.now }
end

-- a sound event's name, nil when it doesn't read
local function sound_name(ev)
  local ok, name = pcall(sound.name, field(ev, "soundevent_hash"))
  return ok and type(name) == "string" and name or nil
end

-- === Cast starters (targeted marks, charges, throws, lobs, walls) ===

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

  local land, yaw, length
  if s.dive_speed and hit then
    land, yaw, length = P.dive_land(pawn, s)
  end

  if land then
    hit = hit + length / s.dive_speed
    g.dive = { o = land, yaw = yaw, at = S.now + hit }
    g.charge_until = math.max(g.charge_until, S.now + hit)
  end

  g.hit_in = hit
  if s.windup then
    g.fires_at = S.now + s.windup
  end

  S.next_scan = 0
  S.list = S.groups

  if debugging() then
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
  g.last = S.now + (s.hit_delay or 0) + range / s.speed + 0.5
  S.list = S.groups

  if debugging() then
    log("%s cast by %s, from his %s", s.name, who(ent), why)
  end
end

-- whether `ent` lobbed `s` within LOB_AGAIN: one throw, one arc
local function lobbed_lately(s, ent)
  local h = handle(ent)
  for _, g in pairs(S.groups) do
    if g.lob and g.spell == s and handle(g.owner) == h and S.now - g.first < LOB_AGAIN then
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
  local land, path = P.predict_arc(raise(o, BODY_Z), v, s, ent)
  if not land then
    return
  end

  local flight = (#path - 1) * CFG.ARC_DT
  local touch = S.now + flight
  if s.bounce then
    land, path = P.bounce_on(path, v, flight + s.arm, s, ent)
  end

  local g = add_group({
    spell = s,
    owner = ent,
    first = S.now,
    last = S.now + (#path - 1) * CFG.ARC_DT,
    logged = true,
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

-- `wall_anim` (Grasping Hands): laid from her cast clip across her aim until real hands arrive.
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

-- === Bullet callback ===

local function bullet_candidates(weapon)
  if bullet_matches[weapon] then
    return bullet_matches[weapon]
  end

  local list = {}
  local wname = weapon:lower()
  for _, s in ipairs(SPELLS) do
    local key = s.bullet or s.ability
    local fired = s.motion == "line" or s.motion == "arc" and s.speed
    if fired and key and wname:find(key:lower(), 1, true) then
      table.insert(list, s)
    end
  end

  bullet_matches[weapon] = list
  return list
end

local function bullet_spell(weapon)
  for _, s in ipairs(bullet_candidates(weapon)) do
    if enabled(s) then
      return s
    end
  end

  return nil
end

local function fire_lob(d, spell, owner)
  local o, dir = d.start_pos, d.direction
  local v = Vector(dir.x * spell.speed, dir.y * spell.speed, dir.z * spell.speed)
  local land, path = P.predict_arc(o, v, spell, owner)
  if not land or not path then
    return
  end

  local flight = (#path - 1) * CFG.ARC_DT
  if S.last_shot then
    S.last_shot.land = land
    S.last_shot.lands_at = S.now + flight
    S.last_shot.path = path
  end

  add_shot(spell, owner, land, path, S.now + flight + (spell.stays or 0), S.now + flight)
  if debugging() then
    log("bullet %s -> %s: lands %.1f m off in %.2f s", d.weapon_name, spell.name,
      dist(land, o, true) / M, flight)
  end
end

local function volley_laid(spell, owner)
  local h = handle(owner)
  for _, g in pairs(S.groups) do
    if g.shot and g.spell == spell and S.now - g.first < 0.1 and handle(g.owner) == h then
      return true
    end
  end

  return false
end

local function fire_lane(d, spell, owner, range, yaw)
  local o, dir = d.start_pos, d.direction
  local c, s = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
  local dx, dy = dir.x * c - dir.y * s, dir.x * s + dir.y * c
  local v = Vector(dx * 1000, dy * 1000, dir.z * 1000)

  local land, path = P.predict_line(o, v, owner, o, range)
  if land then
    local flight = spell.speed and dist(land, o) / spell.speed or 0
    add_shot(spell, owner, land, path, S.now + flight, nil, S.rt - BULLET_LAG)
  end

  return land
end

local function track_bullet(d)
  if not d or type(d.weapon_name) ~= "string" or not d.start_pos or not d.direction then
    return
  end

  local spell = bullet_spell(d.weapon_name)
  if not spell then
    if debugging() then
      debug_log.unmatched_bullet(d)
    end

    return
  end

  local owner = resolve_owner(d.shooter) or d.shooter
  if not valid(owner) then
    return
  end

  if debugging() then
    S.last_shot = { spell = spell, from = d.start_pos, t = S.now }
  end

  if spell.motion == "arc" then
    fire_lob(d, spell, owner)
    return
  end

  local range = U.line_range(owner, spell)
  local yaws = SINGLE_YAW
  if spell.scatter then
    if volley_laid(spell, owner) then
      return
    end

    yaws = spell.scatter
  end

  local land
  for _, yaw in ipairs(yaws) do
    local l = fire_lane(d, spell, owner, range, yaw)
    if l and (yaw == 0 or not land) then
      land = l
    end
  end

  if land and debugging() then
    debug_log.bullet(d, spell, owner, d.start_pos, land)
  end
end

-- === Animation clip & sound callbacks ===

-- Load-time clip dispatch tables: exact hash lookups instead of scanning all SPELLS per clip.
local THROW_BY_CLIP, WALL_BY_CLIP, CHARGE_BY_CLIP, AIM_BY_CLIP = {}, {}, {}, {}
local RELEASE_ANIM_SPELLS, DIVE_LAND_SPELLS = {}, {}

local function add_clip(map, clip, val)
  local list = map[clip]
  if not list then
    list = {}
    map[clip] = list
  end

  list[#list + 1] = val
end

for _, s in ipairs(SPELLS) do
  if not s.aim_anim then
    if s.throw_anim then
      add_clip(THROW_BY_CLIP, s.throw_anim, { s = s, lob = false })
    end

    if s.lob_anim then
      for clip in pairs(s.lob_anim) do
        add_clip(THROW_BY_CLIP, clip, { s = s, lob = true })
      end
    end
  end

  if s.wall_anim then
    add_clip(WALL_BY_CLIP, s.wall_anim, s)
  end

  local cast = s.aim_anim and (s.cast_anim or s.throw_anim)
  if cast then
    add_clip(AIM_BY_CLIP, s.aim_anim, s)
    if cast ~= s.aim_anim then
      add_clip(AIM_BY_CLIP, cast, s)
    end
  end

  if type(s.charge_anim) == "table" then
    for clip, hit in pairs(s.charge_anim) do
      add_clip(CHARGE_BY_CLIP, clip, { s = s, hit = hit })
    end
  elseif s.charge_anim then
    add_clip(CHARGE_BY_CLIP, s.charge_anim, { s = s })
  end

  if s.release_anim then
    RELEASE_ANIM_SPELLS[#RELEASE_ANIM_SPELLS + 1] = s
  end

  if s.dive_speed then
    DIVE_LAND_SPELLS[#DIVE_LAND_SPELLS + 1] = s
  end
end

local function throw_clips(ent, name)
  local list = THROW_BY_CLIP[name]
  if not list then
    return
  end

  for _, e in ipairs(list) do
    local s = e.s
    if enabled(s) and not lacks_ability(ent, s) then
      if e.lob then
        lob_shot(s, ent)
      else
        throw_shot(s, ent)
      end
    end
  end
end

local function track_melee(ent, h, name)
  if not name:find("melee", 1, true) then
    return
  end

  S.melee = S.melee or {}
  if name:find("quick", 1, true) then
    S.melee[h] = nil
  elseif name:find("start$") then
    S.melee[h] = { ent = ent, dash_at = S.now + 0.45 }
  elseif name:find("dash$") then
    local m = S.melee[h] or { ent = ent }
    m.dash_at = S.now
    S.melee[h] = m
  elseif name:find("hit$") then
    S.melee[h] = nil
  end
end

local function note_aim_clip(c, pv)
  if pv and math.abs(S.now - pv.t) < 0.3 then
    c.pv = pv.name
  elseif not (c.aim and math.abs(S.now - c.aim) < 2) then
    c.pv = nil
  end

  c.aim = S.now
end

local function is_aimed_cast(s, c, pv, hi)
  local gap = c.aim and c.cast and c.cast - c.aim
  local lo = s.aim_gap and s.aim_gap[1] or 0.03
  if not (gap and math.abs(S.now - c.cast) < 0.2 and gap >= lo and gap < hi) then
    return false
  end

  if s.aim_particle and not (c.pv and c.pv:find(s.aim_particle, 1, true)) then
    return false
  end

  if s.no_preview and pv and math.abs(S.now - pv.t) < 0.3 then
    return false
  end

  return true
end

local function aim_cast_clip(s, ent, h, name)
  local cast = s.cast_anim or s.throw_anim
  s.clips = s.clips or {}
  s.clips[h] = s.clips[h] or {}
  local c = s.clips[h]
  local pv = previews[h]

  if name == s.aim_anim then
    note_aim_clip(c, pv)
  else
    c.cast = S.now
  end

  local hi = s.aim_gap and s.aim_gap[2] or 2
  if is_aimed_cast(s, c, pv, hi) and enabled(s) then
    c.aim = nil
    c.cast = nil
    cast_shot(s, ent, cast .. " clip")
  elseif name == s.aim_anim or c.aim and math.abs(S.now - c.aim) < hi then
    c.cast = nil
  end
end

local function release_clip(s, ent, name)
  local g = name:find(s.release_anim) and S.groups[mod_key(s, ent)]
  if not (g and g.charge_until and not g.strike_at) then
    return
  end

  if debugging() then
    debug_log.release(s, ent, g)
  end

  g.strike_at = s.strike and S.now + s.strike
  g.charge_until = g.strike_at
end

local function enemy_clip(ent, name)
  local h = handle(ent)
  if name == "cast_start" or name == "aim_item" then
    debug_log.open_probe(ent, name)
  end

  local walls = WALL_BY_CLIP[name]
  if walls then
    for _, s in ipairs(walls) do
      if enabled(s) and not lacks_ability(ent, s) then
        aim_wall(s, ent)
      end
    end
  end

  track_melee(ent, h, name)

  local aimed = AIM_BY_CLIP[name]
  if aimed then
    for _, s in ipairs(aimed) do
      aim_cast_clip(s, ent, h, name)
    end
  end
end

local function track_animation(ent, clip)
  if not valid(ent) or not is_hero(ent) or not is_enemy(ent) then
    return
  end

  local name = field(clip, "name")
  if not name then
    return
  end

  throw_clips(ent, name)
  enemy_clip(ent, name)

  local charges = CHARGE_BY_CLIP[name]
  if charges then
    for _, c in ipairs(charges) do
      if enabled(c.s) and not lacks_ability(ent, c.s) then
        start_charge(c.s, ent, c.hit)
      end
    end
  end

  for _, s in ipairs(RELEASE_ANIM_SPELLS) do
    release_clip(s, ent, name)
  end

  if name == "landing_impact" and debugging() then
    for _, s in ipairs(DIVE_LAND_SPELLS) do
      debug_log.dive_landing(s, ent)
    end
  end

  if debugging() then
    debug_log.clip(ent, clip, name)
  end
end

local function cast_by_sound(sname, src)
  local s = CAST_SOUNDS[sname or ""]
  if not (s and enabled(s)) then
    return
  end

  local at = s.cast_at and s.cast_at[handle(src)]
  if at and math.abs(S.now - at) < 0.3 then
    return
  end

  if not s.charge_anim then
    cast_shot(s, src, "cast sound")
    return
  end

  local g = S.groups[mod_key(s, src)]
  local charging = g and g.charge_at and math.abs(S.now - g.charge_at) < 0.3
  local hit = type(s.charge_anim) == "table" and select(2, next(s.charge_anim)) or nil
  if not charging and not lacks_ability(src, s) then
    start_charge(s, src, hit)
  end
end

local function guardian_sound(ev, sname, g)
  local hit = sname and GUARD_HIT[sname:match("^Guardian%.[^.]+%.(Melee%.%a+)$") or ""]
  if hit then
    S.melee = S.melee or {}
    S.melee[handle(g)] = { ent = g, hit_at = S.now + hit, what = sname }
  end

  if debugging() then
    local what = "sound " .. (sname or tostring(field(ev, "soundevent_hash")))
    local hp = tonumber((select(2, pcall(HERO_LIB.get_health, S.me))))
    local d = U.dist_to_me(try(g, "get_origin")) or -1
    log("guardian %.1f m off: %s, your hp %s", d / M, what, tostring(hp))
    debug_log.note_recent(g, "guardian " .. what)
  end
end

local function track_sound(ev)
  local src = field(ev, "source")
  local sname = sound_name(ev)
  if valid(src) and is_hero(src) and is_enemy(src) then
    cast_by_sound(sname, src)
  end

  debug_log.probe_sound(ev, src, sname)

  local guardian = valid(src) and try(src, "get_class_name") == GUARDIAN
  if guardian and not U.same_team(src) then
    guardian_sound(ev, sname, src)
  end
end

return {
  note_preview = note_preview,
  cast_at_me = cast_at_me,
  start_charge = start_charge,
  track_bullet = track_bullet,
  track_animation = track_animation,
  track_sound = track_sound,
}
