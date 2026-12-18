-- Debug Mode: the measurements and history it logs (cast probe, what enemies did lately,
-- where a shot or dive really landed against where it was drawn).

local U = require("utils.all")
local SPELLS = require("spells.all")
local debugging = require("menu.controls").debugging
local P = require("detect.predict")
local C = require("detect.caster")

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
local dist2 = P.dist2

local PAWN = C.PAWN
local is_hero = C.is_hero
local who = C.who
local match_text = C.match_text
local resolve_owner = C.resolve_owner
local pawn_id = C.pawn_id
local mod_key = require("detect.groups").mod_key

local PROJECTILE = "C_CitadelProjectile"
local ANIM_NEAR = 40 -- m: enemy clips this close are logged (Debug Mode)
local PROBE_SPAN = 0.6 -- s of history listed before a bullet spell's shot
local RECENT_KEEP = 2.5 -- s of history kept for Evade's "you lost N health"
local CAST_PROBE = 1.0 -- s an enemy's cast clip opens the cast probe for
local GUARD_SOUND = 6 * M -- a sourceless sound this near the probed hero is his

local CARRIED_ABILITIES = {} -- ability name -> true for `carried` spells
for _, s in ipairs(SPELLS) do
  if s.carried and s.ability then
    CARRIED_ABILITIES[s.ability] = true
  end
end

local recent = S.recent -- what enemies did lately; U.state's table, as Evade reads it when you are hit
local probe_until = -math.huge -- the cast probe is open until then...
local probe_ent = nil -- ...on this hero
local probes = {} -- particle index -> a skipped effect, measured against the last shot
local last_shot = nil -- Debug Mode: the last bullet shot, to measure skipped effects against
local anim_seen = {} -- "hero:clip" -> logged once
local unmatched_bullets = {} -- weapon name -> its bullets matched no spell (logged once)

local debug_log = {}

-- Debug Mode: a diver's speed while he flies, to tell the dive from the hover
function debug_log.flight(spell, s, v)
  local dive, speed = P.diving(v, spell)
  if dive == s.was_diving and S.rt - (s.fly_log or -1) <= 0.5 then
    return
  end

  s.fly_log = S.rt
  s.was_diving = dive
  local down = math.asin(math.max(-1, math.min(1, -v.z / math.max(1, speed))))
  log("%s: flying %.0f u/s, %.0f deg down%s", spell.name, speed, math.deg(down),
    dive and ", diving" or "")
end

-- Debug Mode: a leap's marked spot against where and when he came down
function debug_log.touchdown(spell, s, p)
  -- along his dive: past the marked spot or short of it
  local f = s.aim_from
  local dx, dy = p.x - s.aim.x, p.y - s.aim.y
  local ax, ay = f and s.aim.x - f.x or 0, f and s.aim.y - f.y or 0
  local n = sqrt(ax * ax + ay * ay)
  local past = n > 1 and (dx * ax + dy * ay) / n / M or 0
  local from_live = s.live and dist(s.live, p) / M or -1
  log("%s: he landed %.1f m from its marked spot (%.1f m past it along his dive), "
    .. "%.1f m from where he aimed last, %.2f s after its marked hit",
    spell.name, dist(s.aim, p) / M, past, from_live, S.now - s.aim_at)
end

-- Debug Mode: the spot a dive was marked at
function debug_log.dive_mark(g, spell, a)
  local f = U.aim_dir(g.landing_ent)
  local down = f and math.deg(math.asin(-f.z)) or -1
  log("%s marked %.2f s into the dive: he aims %.0f deg down, the spot is %.1f m from you, "
    .. "hits in %.2f s", spell.name, S.now - g.first, down, (U.dist_to_me(a) or -1) / M,
    g.aim_at - S.now)
end

-- Debug Mode: what enemy heroes did lately (particles, modifiers, clips, bullets), so a shot or
-- a big hit can list what came before it: an earlier tell to start it by. `ent` nil: owned by no
-- one.
function debug_log.note_recent(ent, what)
  if not debugging() then
    return
  end

  local h = valid(ent) and handle(ent) or nil
  if h then
    -- is_same_team is for heroes only: callers check NPCs' teams themselves
    local ally = is_hero(ent) and HERO_LIB.is_same_team(S.me, ent) == true
    if h == handle(S.me) or ally then
      return
    end
  end

  while recent[1] and (math.abs(S.now - recent[1].t) > RECENT_KEEP or #recent > 300) do
    table.remove(recent, 1)
  end

  table.insert(recent, { t = S.now, h = h, what = what })
end

-- Debug Mode, cast probe: for CAST_PROBE s after an enemy's cast clip, every particle, modifier,
-- sound and bullet is logged as it comes, to find what tells one item's cast from another's.
local function probing()
  return math.abs(S.now - probe_until) <= CAST_PROBE and S.now <= probe_until
end

-- only an enemy hero's, a projectile's or no one's (a projectile's particles are owned by no one)
local function cast_probe(ent, f, ...)
  if not (debugging() and probing()) then
    return
  end

  local cls = valid(ent) and try(ent, "get_class_name")
  if cls and cls ~= PROJECTILE and (cls ~= PAWN or who(ent) ~= "an enemy") then
    return
  end

  log("cast probe: " .. f, ...)
end

-- opens the cast probe on `ent`, and lists what was kept just before it
function debug_log.open_probe(ent, name)
  if not debugging() then
    return
  end

  probe_until = S.now + CAST_PROBE
  probe_ent = ent
  log("cast probe: %s by %s, %d kept before it", name, tostring(handle(ent)), #recent)

  for _, r in ipairs(recent) do
    if math.abs(S.now - r.t) <= 0.5 then
      log("cast probe:   -%.2f s %s%s", S.now - r.t, r.what, r.h and "" or " (no owner)")
    end
  end
end

-- degrees between `pawn`'s aim and you, as text ("?" when unknown)
function debug_log.aim_off_you(pawn)
  local f = U.aim_dir(pawn)
  local o = try(pawn, "get_origin")
  local me = S.me and try(S.me, "get_origin")
  if not (f and o and me) then
    return "?"
  end

  local dx, dy = me.x - o.x, me.y - o.y
  local fl = sqrt(f.x * f.x + f.y * f.y)
  local d = sqrt(dx * dx + dy * dy)
  if d <= 0 or fl <= 0.01 then
    return "?"
  end

  local cos = math.max(-1, math.min(1, (f.x * dx + f.y * dy) / (fl * d)))
  return ("%.0f"):format(math.deg(math.acos(cos)))
end

-- Debug Mode: records the last bullet shot so skipped effects (orbs, impacts) can be measured against it
function debug_log.note_shot(spell, from)
  if not debugging() then
    return nil
  end

  last_shot = { spell = spell, from = from, t = S.now }
  return last_shot
end

-- Debug Mode: the particle for the cast probe and Evade's history, and a bullet spell's skipped
-- effect (an orb's hover, its impact) to measure against the last shot
function debug_log.particle(d, owner)
  debug_log.note_recent(owner, "particle " .. U.short_name(d.name))

  local on = valid(d.entity) and try(d.entity, "get_class_name") or nil
  cast_probe(valid(owner) and owner or d.entity, "particle %s, owner %s, on %s", d.name,
    valid(owner) and who(owner) or "none", tostring(on))

  local shot = last_shot
  if shot and math.abs(S.now - shot.t) < 6 and shot.spell.skip and match_text(d.name, shot.spell.skip) then
    probes[d.index] = { shot = shot, name = d.name }
  end
end

-- the nearest a path passes `me` on the map: { dd = distance squared, z = its height over him }
local function nearest_pass(path, me)
  local near
  for i = 2, #path do
    local p, q = path[i - 1], path[i]
    local ex, ey = q.x - p.x, q.y - p.y
    local along_t = ((me.x - p.x) * ex + (me.y - p.y) * ey) / math.max(1, ex * ex + ey * ey)
    local t = math.max(0, math.min(1, along_t))
    local dd = (p.x + ex * t - me.x) ^ 2 + (p.y + ey * t - me.y) ^ 2
    if not near or dd < near.dd then
      near = { dd = dd, z = p.z + (q.z - p.z) * t - me.z }
    end
  end

  return near
end

-- Debug Mode: where a bullet spell's skipped effect went off, against its shot and drawn arc
local function shot_probe(pr, pos)
  local shot = pr.shot
  local me = shot.path and S.me and try(S.me, "get_origin")
  -- a lob's nearest pass to you: what draw's ARC_BODY (`contact`) must cover
  local near = me and nearest_pass(shot.path, me)

  local landed = ""
  if shot.land then
    landed = (", %.1f m from where it was drawn landing, %.2f s after that"):format(
      dist(pos, shot.land, true) / M, S.now - shot.lands_at)
  end

  local passed = ""
  if near then
    passed = ("; it went off %.1f m from you, its drawn arc passed %.2f m from you, "
      .. "%.1f m over your feet"):format(dist(pos, me, true) / M, sqrt(near.dd) / M, near.z / M)
  end

  log("%s: %s %.1f m from the shot, %.2f s after%s%s", shot.spell.name, U.short_name(pr.name),
    dist(pos, shot.from) / M, S.now - shot.t, landed, passed)
end

function debug_log.update_particle(d, pos)
  local pr = probes[d.index]
  if pr and pos and d.control_point == 0 then
    probes[d.index] = nil
    shot_probe(pr, pos)
  end
end

function debug_log.destroy_particle(d)
  probes[d.index] = nil
end

-- Debug Mode: how far and long a projectile particle flew, to set `range` and `speed`
function debug_log.projectile_flight(ev)
  local to = ev.cps[0] and ev.cps[0].origin
  local is_proj = ev.spell.projectile and (ev.low or ev.name:lower()):find(ev.spell.projectile, 1, true)
  if not (to and ev.from and is_proj) then
    return
  end

  local flown = dist(to, ev.from)
  local t = S.now - ev.from_t
  log("%s flight: %.1f m in %.2f s (%.0f u/s average)", ev.spell.name, flown / M, t,
    t > 0 and flown / t or 0)
end

-- a modifier added: into the history and the cast probe, and named when it is on you
function debug_log.modifier_add(mod, target, abil, mine)
  local name = tostring(try(mod, "get_name"))

  if not mine then
    debug_log.note_recent(target, "modifier " .. name)
    -- which of a `carried` spell's modifiers (Air Drop) marks the drop
    if CARRIED_ABILITIES[abil] then
      log("modifier on %s: %s (ability %s)", who(target), name, abil)
    end
  end

  cast_probe(target, "modifier %s on %s (ability %s)", name, who(target), abil)

  if mine then
    log("modifier on you: %s / %s (ability %s)", name, tostring(try(mod, "get_vdata_class_name")),
      abil)
  end
end

-- Debug Mode: a bullet that is no spell's
function debug_log.unmatched_bullet(d)
  -- your own weapons, once each, to fill in `bullet`
  local yours = S.me and handle(d.shooter) == handle(S.me)
  if yours and not unmatched_bullets[d.weapon_name] then
    unmatched_bullets[d.weapon_name] = true
    log("bullet from %s matches no line spell", d.weapon_name)
  end

  local shooter = resolve_owner(d.shooter) or d.shooter
  debug_log.note_recent(shooter, "bullet " .. d.weapon_name)
  cast_probe(shooter, "bullet %s", d.weapon_name)
end

-- what `owner` showed in the moments before his shot, as text
local function recent_before(owner)
  local seen = {}
  for _, r in ipairs(recent) do
    local age = S.now - r.t
    local his = not r.h or r.h == handle(owner)
    if his and age >= 0 and age <= PROBE_SPAN then
      table.insert(seen, ("%s -%.2f s"):format(r.what, age))
    end
  end

  return #seen > 0 and table.concat(seen, ", ") or "nothing"
end

-- Debug Mode: a bullet lane's length, start and nearest pass to you (a hit from well outside it
-- means the lane is wrong), and what its shooter showed just before it
function debug_log.bullet(d, spell, owner, o, land)
  local so = try(owner, "get_origin")
  local me = S.me and try(S.me, "get_origin")
  local near = me and nearest_pass({ o, land }, me)

  log("bullet %s -> %s: lane %.1f m, starts %.1f m from its shooter, passes %.1f m from you",
    d.weapon_name, spell.name, dist(land, o) / M,
    so and dist(o, so) / M or -1, near and sqrt(near.dd) / M or -1)

  if handle(owner) ~= handle(S.me) then
    log("%s fired; before it: %s", spell.name, recent_before(owner))
  end
end

-- Debug Mode: where you stand against his aim as he lets a charge go: a hit taken from outside
-- the lane means the lane is wrong
function debug_log.release(s, ent, g)
  local o = try(ent, "get_origin")
  local f = U.aim_dir(ent)
  local me = S.me and try(S.me, "get_origin")
  local n = o and f and me and sqrt(f.x * f.x + f.y * f.y) * M or 0

  local along_m, off_m, above_m = -1, -1, 0
  if n > 0 then
    local dx, dy = me.x - o.x, me.y - o.y
    along_m = (dx * f.x + dy * f.y) / n
    off_m = math.abs(dx * f.y - dy * f.x) / n
    above_m = (me.z - o.z) / M
  end

  log("%s let go %.2f s into the charge: you are %.1f m along his aim, %.1f m off it, "
    .. "%.1f m above him", s.name, S.now - (g.charge_at or S.now), along_m, off_m, above_m)
end

-- Debug Mode: a dive's drawn landing (`dive_speed`) against where and when he came down
function debug_log.dive_landing(s, ent)
  local g = S.groups[mod_key(s, ent)]
  local dv = g and g.dive
  local o = dv and not dv.logged and try(ent, "get_origin")
  if not o then
    return
  end

  dv.logged = true
  local dx, dy = o.x - dv.o.x, o.y - dv.o.y
  local cy, sy = math.cos(dv.yaw), math.sin(dv.yaw)
  log("%s: he landed %.1f m from its drawn spot (%.1f m past it along his aim, %.1f m across), "
    .. "%.2f s after its drawn hit", s.name, dist(o, dv.o, true) / M, (dx * cy + dy * sy) / M,
    (dy * cy - dx * sy) / M, S.now - dv.at)
end

-- Debug Mode: an enemy's clips near you, each once per hero with its length: a cast clip can be
-- a spell's earliest tell
function debug_log.clip(ent, clip, name)
  -- run, idle and lean clips tell nothing of a cast
  local moving = name:find("_idle", 1, true) or name:find("run_", 1, true)
    or name:find("loco_lean", 1, true)
  if moving then
    return
  end

  debug_log.note_recent(ent, "anim " .. name)
  local d = U.dist_to_me(try(ent, "get_origin"))
  if not d or d > ANIM_NEAR * M then
    return
  end

  local key = tostring(handle(ent)) .. ":" .. name
  if anim_seen[key] then
    return
  end

  anim_seen[key] = true
  log("anim: %s (hero %s, %.1f m off) started %s, %.2f s", who(ent),
    tostring(pawn_id(ent)), d / M, name, tonumber(field(clip, "duration")) or -1)
end

-- Debug Mode, cast probe: the probed hero's sounds (or a sourceless one near him), to find an
-- item's own cast sound
function debug_log.probe_sound(ev, src, sname)
  if not (debugging() and probing() and valid(probe_ent)) then
    return
  end

  local o = not valid(src) and field(ev, "position")
  local p = o and try(probe_ent, "get_origin")
  local near = p and dist2(o, p) < GUARD_SOUND * GUARD_SOUND
  local his = valid(src)
    and (handle(src) == handle(probe_ent) or try(src, "get_class_name") == PROJECTILE)
  if not (near or his) then
    return
  end

  local where = ""
  if near then
    where = " (no source, near him)"
  elseif valid(src) then
    where = " on " .. tostring(try(src, "get_class_name"))
  end

  cast_probe(valid(src) and src or nil, "sound %s%s",
    sname or tostring(field(ev, "soundevent_hash")), where)
end

return debug_log
