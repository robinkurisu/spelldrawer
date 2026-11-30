-- Animation clips and sounds: an enemy's cast delay never reaches the client, so his clips
-- and sounds are often the earliest tell (throws, melee, item aims, guardians).

local U = require("spelldrawer_util")
local SPELLS = require("spelldrawer_spells")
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

local CHARGE_SPELLS = require("detect.caster").CHARGE_SPELLS -- entries with a `charge_particle` or `charge_anim`
local THROW_SPELLS = require("detect.caster").THROW_SPELLS -- entries with a `throw_anim` or `lob_anim`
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

-- `throw_anim` / `lob_anim` clips (an item's, with `aim_anim`, go by aim_cast_clip instead)
local function throw_clips(ent, name)
  for _, s in ipairs(THROW_SPELLS) do
    local lob = s.lob_anim and s.lob_anim[name]
    local thrown = lob or name == s.throw_anim
    if thrown and not s.aim_anim and enabled(s) and not lacks_ability(ent, s) then
      if lob then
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
local function is_aimed_cast(s, c, pv)
  local gap = c.aim and c.cast and c.cast - c.aim
  local lo = (s.aim_gap or {})[1] or 0.03
  local hi = (s.aim_gap or {})[2] or 2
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
  local cast = s.aim_anim and (s.cast_anim or s.throw_anim)
  if not cast or (name ~= cast and name ~= s.aim_anim) then
    return
  end

  s.clips = s.clips or {}
  s.clips[h] = s.clips[h] or {}
  local c = s.clips[h]
  local pv = previews[h]

  if name == s.aim_anim then
    note_aim_clip(c, pv)
  else
    c.cast = S.now
  end

  local hi = (s.aim_gap or {})[2] or 2
  if is_aimed_cast(s, c, pv) and enabled(s) then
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
  local g = s.release_anim and name:find(s.release_anim) and S.groups[mod_key(s, ent)]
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

-- `charge_anim` starts a wind-up's charge (an enemy's cast delay doesn't reach the client)
local function charge_clip(s, ent, name)
  local hit = type(s.charge_anim) == "table" and s.charge_anim[name]
  local starts = hit or s.charge_anim == name
  if starts and enabled(s) and not lacks_ability(ent, s) then
    start_charge(s, ent, hit or nil)
  end

  release_clip(s, ent, name)

  if name == "landing_impact" and debugging() then
    debug_log.dive_landing(s, ent)
  end
end

-- an enemy's clip: the cast probe, and the wall casts, melee and item aims it may start
local function enemy_clip(ent, name)
  local h = handle(ent)
  if name == "cast_start" or name == "aim_item" then
    debug_log.open_probe(ent, name)
  end

  for _, s in ipairs(SPELLS) do
    if s.wall_anim == name and enabled(s) and not lacks_ability(ent, s) then
      aim_wall(s, ent)
    end
  end

  track_melee(ent, h, name)

  for _, s in ipairs(SPELLS) do
    aim_cast_clip(s, ent, h, name)
  end
end

-- A hero started an animation clip. An enemy's cast delay doesn't reach the client, so clips are
-- often the earliest tell of a cast.
local function track_animation(ent, clip)
  if not valid(ent) or not is_hero(ent) then
    return
  end

  local name = field(clip, "name")
  -- nameless, it would match every entry without a `throw_anim`
  if not name then
    return
  end

  throw_clips(ent, name)
  if is_enemy(ent) then
    enemy_clip(ent, name)
  end

  for _, s in ipairs(CHARGE_SPELLS) do
    charge_clip(s, ent, name)
  end

  if debugging() then
    debug_log.clip(ent, clip, name)
  end
end

-- an NPC's team number (is_same_team is for heroes only)
local function team(e)
  return tonumber(field(e, "m_iTeamNum"))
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
  if not S.me then
    return
  end

  local src = field(ev, "source")
  if valid(src) and is_hero(src) and is_enemy(src) then
    cast_by_sound(ev, src)
  end

  if debugging() and debug_log.probing() and valid(debug_log.probe_ent) then
    debug_log.probe_sound(ev, src)
  end

  -- is_same_team is for heroes only: a guardian's team is read off m_iTeamNum
  local guardian = valid(src) and try(src, "get_class_name") == GUARDIAN
  if guardian and team(src) ~= team(S.me) then
    guardian_sound(ev, src)
  end
end

return {
  track_animation = track_animation,
  track_sound = track_sound,
}
