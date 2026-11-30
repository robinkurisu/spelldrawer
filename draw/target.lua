-- "target" spells: cast at one hero. While its tell is up and it is aimed at you, a line from the
-- caster to you and a ring closing in on you, timed to the hit: `hit_delay` after the tell, plus
-- the flight at `speed`. A target once picked stays picked.

local U = require("spelldrawer_util")
local ui = require("spelldrawer_menu").ui

local CFG = U.CFG
local S = U.state
local try = U.try
local valid = U.valid
local fmt = U.fmt
local pi = math.pi

local state = require("draw.common").state
local areas = require("draw.common").areas
local paths = require("draw.common").paths
local zone = require("draw.common").zone
local on_me = require("draw.common").on_me
local BANDS = require("draw.shapes").BANDS
local project = require("draw.shapes").project
local rgba = require("draw.shapes").rgba
local world_ring = require("draw.shapes").world_ring
local text = require("draw.shapes").text
local fan = require("draw.shapes").fan

local HERO_R = 20 -- units: a hero's half-width

-- `tracked` (Decay): a shot that follows its target, once the scan has found it, is its own tell.
-- Aimed at you when it heads your way (within 20 deg, from where it was first seen); it hits when
-- it gets to you at its closing speed, never slower than its `speed` (early is safe, as the parry
-- holds 0.8 s). Returns when it hits you, or nil when it isn't coming at you.
-- shortcut: one flying at an ally in line with you heads your way too, and costs the parry
local function tracked_shot_at(rec, spell, me)
  local p = valid(rec.ent) and try(rec.ent, "get_origin")
  if not p then
    return nil
  end

  local tx, ty, tz = me.x - p.x, me.y - p.y, me.z + CFG.BODY_Z - p.z
  local pd = math.sqrt(tx * tx + ty * ty + tz * tz)
  if not rec.shot_t then
    rec.shot_p, rec.shot_d, rec.shot_t = p, pd, S.now
  else
    local q, dt = rec.shot_p, S.now - rec.shot_t
    local mx, my, mz = p.x - q.x, p.y - q.y, p.z - q.z
    local moved = math.sqrt(mx * mx + my * my + mz * mz)
    if dt >= 0.03 and moved > 1 and pd > 1 then
      rec.at_me = rec.at_me or (mx * tx + my * ty + mz * tz) / (moved * pd) >= 0.94
      rec.closing = math.max(spell.speed, math.min(1.5 * spell.speed, (rec.shot_d - pd) / dt))
    end
  end

  if not rec.at_me then
    return nil
  end

  -- a scan builds its group anew: measured again
  return S.now + pd / (rec.closing or spell.speed)
end

-- `mark_modifier`: you are its target while you wear its mark (a chain can break before the pull).
-- A mark that is its own tell (no caster `modifier`: Death Slam's lock-on) holds until the hit. A
-- channel that then throws its hit (`modifier` and `speed`: Still Life) holds once it is over, the
-- shot on its way; its caster's modifier gone before then (unseen for 1.5 scans) is a cancel.
local function mark_at_me(rec, spell)
  local due = rec.first + (spell.hit_delay or 0) - CFG.TAIL_GRACE
  local thrown = spell.modifier and spell.speed and S.now >= due
  local cancelled = spell.modifier and rec.mod_at and S.now - rec.mod_at > CFG.SCAN_EVERY * 1.5
    and S.now < due
  local worn_now = on_me(spell.mark_modifier)
  -- a `mark_only` mark back after a cleanse starts its own fuse
  if not state.sim and spell.mark_only and not rec.at_me and worn_now then
    rec.first = S.now
  end

  rec.at_me = not cancelled and (state.sim or thrown and rec.at_me or worn_now
    or not spell.modifier and not spell.mark_only and rec.at_me)
end

-- aimed at you by his aim: you in its range and in its targeting cone, or marked on you
local function aimed_at_me(rec, owner, spell, hero, d, dx, dy, marked)
  local f = U.aim_dir(hero)
  local range = U.ability_value(owner, spell, spell.range_prop, spell.range or 10)
  local off = f and math.abs((math.atan(dy, dx) - math.atan(f.y, f.x) + pi) % (2 * pi) - pi)
  local in_cone = off ~= nil and off <= math.rad((spell.angle or 90) / 2)
  rec.at_me = marked or d <= range + HERO_R and in_cone
end

-- the line from the caster to you, in pieces so it shows with either end off screen
local function draw_target_line(o, me, dx, dy, color)
  local pts = {}
  for k = 0, BANDS do
    local u = k / BANDS
    local p = Vector(o.x + dx * u, o.y + dy * u, o.z + CFG.BODY_Z + (me.z - o.z) * u)
    pts[k + 1] = project(p) or false
  end

  fan(nil, pts, color)
end

-- the ring on you, and one closing in on it, on it as the spell hits
local function draw_target_rings(me, at, spell, color)
  local left = math.max(0, at - S.now)
  local closing = 30 + 60 * math.min(1, left / math.max(0.1, spell.hit_delay or 0.5))
  world_ring(me, 30, rgba(color, 230), 2, 32)
  world_ring(me, closing, rgba(color, 160), 2, 32)
  local c = project(me)
  if ui.sp_labels:Get() and c then
    text(Vec2(c.x + 8, c.y - 8), fmt("%s on you, %.2f s", spell.name, left), color)
  end
end

-- "target" spells: whether it is aimed at you, and if so its line, its ring and its danger area.
local function draw_target(rec, owner, spell, color)
  local hero = rec.caster or owner
  local o = valid(hero) and try(hero, "get_origin")
  local me = S.me and try(S.me, "get_origin")
  if not (o and me) then
    return
  end

  local dx, dy = me.x - o.x, me.y - o.y
  local d = math.sqrt(dx * dx + dy * dy)
  local marked = S.now - (S.targeted[spell.id] or -math.huge) < 1
  -- the look during the cast delay; from a cast clip (`cast_anim`) 0.2 s, as a bot is still
  -- turning to you as it starts
  local looking = S.now <= rec.first + (spell.hit_delay or 0) + (spell.cast_anim and 0.2 or 0.05)

  local shot_at
  if spell.tracked and not state.sim and rec.ent then
    shot_at = tracked_shot_at(rec, spell, me)
    if not shot_at then
      return
    end
  elseif spell.mark_modifier then
    mark_at_me(rec, spell)
  elseif not rec.at_me and (marked or looking) then
    aimed_at_me(rec, owner, spell, hero, d, dx, dy, marked)
  end

  if not rec.at_me then
    return
  end

  -- from a cast clip the shot left where its caster stood then (`cast_from`), wherever he has gone
  local cf = rec.cast_from
  if cf then
    d = math.sqrt((me.x - cf.x) ^ 2 + (me.y - cf.y) ^ 2)
  end

  local at = shot_at or rec.first + (spell.hit_delay or 0) + (spell.speed and d / spell.speed or 0)
  if S.now > at + CFG.TAIL_GRACE then
    return
  end

  -- thrown: kept until it lands, its caster's modifier gone or not
  local thrown = spell.mark_modifier and spell.modifier and spell.speed
    and S.now >= rec.first + (spell.hit_delay or 0)
  if thrown then
    rec.last = math.max(rec.last or 0, at)
  end

  zone({ kind = "target", x = me.x, y = me.y, z = me.z, r = HERO_R, at = at })
  if paths() then
    draw_target_line(o, me, dx, dy, color)
  end

  if not areas() then
    return -- hidden, but Evade still parries it
  end

  draw_target_rings(me, at, spell, color)
end

return {
  draw_target = draw_target,
}
