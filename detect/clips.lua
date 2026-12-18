-- Animation clips and sounds: an enemy's cast delay never reaches the client, so his clips
-- and sounds are often the earliest tell (throws, melee, item aims, guardians).

local U = require("utils.all")
local SPELLS = require("spells.all")
local debug_log = require("detect.debuglog")

local CFG = U.CFG
local S = U.state
local try = U.try
local field = U.field
local valid = U.valid
local handle = U.handle
local log = U.log
local M = CFG.UNITS_PER_M

local enabled = require("detect.common").enabled
local debugging = require("detect.common").debugging
local is_hero = require("detect.common").is_hero
local is_enemy = require("detect.common").is_enemy
local mod_key = require("detect.common").mod_key
local sound_name = require("detect.common").sound_name

local CAST_SOUNDS = require("detect.caster").CAST_SOUNDS -- sound name -> the entry with that `cast_sound`
local lacks_ability = require("detect.caster").lacks_ability
local start_charge = require("detect.casts").start_charge
local throw_shot = require("detect.casts").throw_shot
local cast_shot = require("detect.casts").cast_shot
local lob_shot = require("detect.casts").lob_shot
local aim_wall = require("detect.casts").aim_wall
local previews = require("detect.particles").previews

local GUARDIAN = "C_NPC_TrooperBoss"

local GUARD_HIT = { -- s from a guardian's melee sound to its hit. shortcut: Tier 1 timings, used for every tier; measure the others in Debug Mode
  ["Melee.Swing"] = 0.43,
  ["Melee.Slam"] = 0.52,
}

-- Load-time clip dispatch tables: every enemy clip checks exact hash lookups instead of scanning
-- all spells (only `release_anim`, 4 spells, uses Lua pattern matching).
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

-- `throw_anim` / `lob_anim` clips (an item's, with `aim_anim`, go by aim_cast_clip instead)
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

-- A heavy melee's clips, for Evade to parry by: its wind-up (..._start), his lunge (..._dash)
-- ~0.45 s later, then ..._hit. A light melee (melee_quick_*) opens with ..._start too but can't
-- be parried: it drops the wind-up.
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

-- the preview comes once, just before his first aim clip, and names the aim it began; an old one
-- left from an earlier cast doesn't
local function note_aim_clip(c, pv)
  if pv and math.abs(S.now - pv.t) < 0.3 then
    c.pv = pv.name
  elseif not (c.aim and math.abs(S.now - c.aim) < 2) then
    c.pv = nil
  end

  c.aim = S.now
end

-- whether the aim and cast clips now make a cast of item `s`
local function is_aimed_cast(s, c, pv, hi)
  local gap = c.aim and c.cast and c.cast - c.aim
  local lo = s.aim_gap and s.aim_gap[1] or 0.03
  -- abs: curtime restarts on each map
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

-- An item cast by two clips (`aim_anim`, then `cast_anim` or `throw_anim`): he aims for as long
-- as he likes, and his click is the cast clip, `aim_gap` { from, to } s after the aim (default
-- 0.03-2). The clips are every item's, so the "_preview" particle his aim began with must be
-- this item's (`aim_particle`), or there must be none (`no_preview`, an instant cast).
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
    -- one cast, one throw
    c.aim = nil
    c.cast = nil
    cast_shot(s, ent, cast .. " clip")
  elseif name == s.aim_anim or c.aim and math.abs(S.now - c.aim) < hi then
    -- a cast clip that wasn't this item's is done with, or another item's click counts for the
    -- next aim; one with no aim yet waits for it (an instant cast's clips come cast first)
    c.cast = nil
  end
end

-- `release_anim`: the clip he lets go with ends the charge. The first one only: Apollo's in-air
-- clip follows his ground one as the lunge lifts him.
local function release_clip(s, ent, name)
  local g = name:find(s.release_anim) and S.groups[mod_key(s, ent)]
  if not (g and g.charge_until and not g.strike_at) then
    return
  end

  if debugging() then
    debug_log.release(s, ent, g)
  end

  -- `strike`: the lane stays on his aim until the stab lands, timed to it
  g.strike_at = s.strike and S.now + s.strike
  g.charge_until = g.strike_at
end

-- an enemy's clip: the cast probe, and the wall casts, melee and item aims it may start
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

-- A hero started an animation clip. An enemy's cast delay doesn't reach the client, so clips are
-- often the earliest tell of a cast.
local function track_animation(ent, clip)
  -- yours and your allies' are never drawn: no group, scan or wall trace for them
  if not valid(ent) or not is_hero(ent) or not is_enemy(ent) then
    return
  end

  local name = field(clip, "name")
  -- nameless, it would match every entry without a `throw_anim`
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

-- `cast_sound`: an enemy's cast sound casts its spell from him, once per cast (his clips may
-- have told of it already)
local function cast_by_sound(ev, src)
  local s = CAST_SOUNDS[sound_name(ev) or ""]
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

-- An enemy guardian's melee shows no clip, particle or modifier in Lua: its wind-up sound is the
-- tell, and Evade parries it as a heavy melee (S.melee with `hit_at`)
local function guardian_sound(ev, g)
  local name = sound_name(ev)
  local hit = name and GUARD_HIT[name:match("^Guardian%.[^.]+%.(Melee%.%a+)$") or ""]
  if hit then
    S.melee = S.melee or {}
    S.melee[handle(g)] = { ent = g, hit_at = S.now + hit, what = name }
  end

  if debugging() then
    local what = "sound " .. (name or tostring(field(ev, "soundevent_hash")))
    local hp = tonumber((select(2, pcall(HERO_LIB.get_health, S.me))))
    local d = U.dist_to_me(try(g, "get_origin")) or -1
    log("guardian %.1f m off: %s, your hp %s", d / M, what, tostring(hp))
    debug_log.note_recent(g, "guardian " .. what)
  end
end

-- A sound started: an enemy's cast sound, the cast probe, a guardian's swing.
local function track_sound(ev)
  local src = field(ev, "source")
  if valid(src) and is_hero(src) and is_enemy(src) then
    cast_by_sound(ev, src)
  end

  debug_log.probe_sound(ev, src)

  local guardian = valid(src) and try(src, "get_class_name") == GUARDIAN
  if guardian and not U.same_team(src) then
    guardian_sound(ev, src)
  end
end

return {
  track_animation = track_animation,
  track_sound = track_sound,
}
