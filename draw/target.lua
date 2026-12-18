-- "target" spells: cast at one hero. While its tell is up and it is aimed at you, a line from the
-- caster to you and a ring closing in on you, timed to the hit: `hit_delay` after the tell, plus
-- the flight at `speed`. A target once picked stays picked.

local U = require("utils.all")
local C = require("draw.common")
local D = require("draw.shapes")

local CFG = U.CFG
local S = U.state
local try = U.try
local valid = U.valid
local fmt = U.fmt
local pi = math.pi
local WHITE = D.WHITE

local HERO_R = CFG.HERO_R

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

  local v = C.view(rec)
  local tx, ty, tz = me.x - p.x, me.y - p.y, me.z + CFG.BODY_Z - p.z
  local pd = math.sqrt(tx * tx + ty * ty + tz * tz)
  if not v.shot_t then
    v.shot_p, v.shot_d, v.shot_t = p, pd, S.now
  else
    local q, dt = v.shot_p, S.now - v.shot_t
    local mx, my, mz = p.x - q.x, p.y - q.y, p.z - q.z
    local moved = math.sqrt(mx * mx + my * my + mz * mz)
    if dt >= 0.03 and moved > 1 and pd > 1 then
      rec.at_me = rec.at_me or (mx * tx + my * ty + mz * tz) / (moved * pd) >= 0.94
      v.closing = math.max(spell.speed, math.min(1.5 * spell.speed, (v.shot_d - pd) / dt))
    end
  end

  if not rec.at_me then
    return nil
  end

  return S.now + pd / (v.closing or spell.speed)
end

-- `mark_modifier`: you are its target while you wear its mark (a chain can break before the pull).
-- A mark that is its own tell (no caster `modifier`: Death Slam's lock-on) holds until the hit.
-- When a caster `modifier` is also set, his modifier gone before the hit (unseen for 1.5 scans) is
-- a cancel.
local function mark_at_me(rec, spell)
  local due = rec.first + (spell.hit_delay or 0) - CFG.TAIL_GRACE
  local cancelled = spell.modifier and rec.mod_at and S.now - rec.mod_at > CFG.SCAN_EVERY * 1.5
    and S.now < due
  local worn_now = C.on_me(spell.mark_modifier)
  -- a `mark_only` mark back after a cleanse starts its own fuse
  if spell.mark_only and not rec.at_me and worn_now then
    rec.first = S.now
  end

  rec.at_me = not cancelled and (worn_now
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
local function draw_target_line(o, me, dx, dy)
  local pts = {}
  for k = 0, D.BANDS do
    local u = k / D.BANDS
    local p = Vector(o.x + dx * u, o.y + dy * u, o.z + CFG.BODY_Z + (me.z - o.z) * u)
    pts[k + 1] = D.project(p) or false
  end

  D.glow_stroke(pts, WHITE)
end

-- the ring on you, and one closing in on it, on it as the spell hits
local function draw_target_rings(me, at, spell)
  local left = math.max(0, at - S.now)
  local closing = 30 + 60 * math.min(1, left / math.max(0.1, spell.hit_delay or 0.5))
  D.world_ring(me, 30, D.rgba(WHITE, 230), 2, 32)
  D.world_ring(me, closing, D.rgba(WHITE, 160), 2, 32)
  D.world_label(me, fmt("%s on you, %.2f s", spell.name, left), WHITE)
end

-- "target" spells: whether it is aimed at you, and if so its line, its ring and its danger area.
local function draw_target(rec, owner, spell)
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
  if spell.tracked and rec.ent then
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

  C.zone({ kind = "target", x = me.x, y = me.y, z = me.z, r = HERO_R, at = at }, spell)
  local show_path, show_area = C.paths(), C.areas()
  if not (show_path or show_area) then
    return -- hidden, but Evade still parries it
  end

  C.queue(spell, function()
    if show_path then
      draw_target_line(o, me, dx, dy)
    end

    if show_area then
      draw_target_rings(me, at, spell)
    end
  end)
end

return {
  draw_target = draw_target,
}
